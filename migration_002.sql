begin;

create table public.reservations (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null default auth.uid() references public.members(id) on delete cascade,
  book_id uuid not null references public.books(id) on delete cascade,
  reserved_at timestamptz not null default clock_timestamp(),
  notified_at timestamptz,
  closed_at timestamptz
);

create unique index reservations_one_open on public.reservations(member_id, book_id)
  where closed_at is null;

alter table public.reservations enable row level security;
revoke all on public.reservations from public, anon, authenticated;
grant select, insert(book_id) on public.reservations to authenticated;
create policy read_my_reservations on public.reservations for select
  to authenticated using (member_id = (select auth.uid()));
create policy reserve_for_myself on public.reservations for insert
  to authenticated with check (member_id = (select auth.uid()));

-- The caller can reserve a title without gaining access to the borrower's loan.
create function public.require_outstanding_loan() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.loans where book_id = new.book_id and returned_on is null
    order by id limit 1 for share;
  if not found then
    raise exception 'This title has no outstanding loan.' using errcode = '23514';
  end if;
  return new;
end $$;
revoke all on function public.require_outstanding_loan() from public, anon, authenticated;
create trigger validate_reservation before insert on public.reservations
  for each row execute function public.require_outstanding_loan();

-- Each waiting member gets a persistent, private in-app return notification.
create function public.record_return_notifications() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.reservations set notified_at = clock_timestamp()
    where book_id = new.book_id and closed_at is null and notified_at is null;
  return new;
end $$;
revoke all on function public.record_return_notifications() from public, anon, authenticated;
create trigger notify_on_return after update of returned_on on public.loans
  for each row when (old.returned_on is null and new.returned_on is not null)
  execute function public.record_return_notifications();

-- Only aggregate counts leave the database through this service-only RPC.
create function public.popular_books() returns table(title text, author text, borrow_count bigint)
language sql stable security invoker set search_path = '' as $$
  select b.title, b.author, count(l.id) from public.books b
  join public.loans l on l.book_id = b.id
  group by b.id order by count(l.id) desc, b.title collate "C", b.id limit 3
$$;
revoke all on function public.popular_books() from public, anon, authenticated;
grant execute on function public.popular_books() to service_role;
grant select on public.books, public.loans to service_role;

do $$
declare
  sample record;
  rejected boolean := false;
  notice_seen boolean;
  private_rows boolean;
begin
  select id, member_id, book_id into strict sample from public.loans
    where returned_on is null order by id limit 1;
  -- Roll back the verification's reservation and simulated return.
  begin
    insert into public.reservations(member_id,book_id) values(sample.member_id,sample.book_id);
    begin
      insert into public.reservations(member_id,book_id) values(sample.member_id,sample.book_id);
    exception when unique_violation then rejected := true;
    end;
    update public.loans set returned_on = current_date where id = sample.id;
    select notified_at is not null into notice_seen from public.reservations
      where member_id = sample.member_id and book_id = sample.book_id and closed_at is null;
    raise exception using errcode = 'Z0001';
  exception when sqlstate 'Z0001' then null;
  end;
  select relrowsecurity and not has_table_privilege('anon', 'public.reservations','SELECT')
    into private_rows from pg_class where oid = 'public.reservations'::regclass;
  raise notice '[1/3] duplicate open reservation blocked .... %', case when rejected then 'PASS' else 'FAIL' end;
  raise notice '[2/3] return notification recorded .......... %', case when notice_seen then 'PASS' else 'FAIL' end;
  raise notice '[3/3] reservation privacy enabled ........... %', case when private_rows then 'PASS' else 'FAIL' end;
end $$;
commit;
