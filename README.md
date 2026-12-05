# Community Library

A single-file library catalogue backed by Supabase. Visitors can browse books and see the three most borrowed titles. Member records, loan history, and reservation notifications stay private.

**Deployment status** — Both migrations and the catalogue have passed local checks. The hosted project, live function URL, and hosted screenshots are pending.

![Local catalogue showing eight books and the three most borrowed titles](screenshots/local-catalogue.png)

## Run against a Supabase project

1. In a fresh Supabase project's SQL Editor, run [migration.sql](migration.sql), followed by [migration_002.sql](migration_002.sql). Each script should print three `PASS` notices. The first migration creates and seeds the tables. Run it once per database.
2. With an authenticated Supabase CLI, run the following command from the repository root. Replace `YOUR_PROJECT_REF` with the hosted project reference.

   ```sh
   supabase functions deploy popular-books --project-ref YOUR_PROJECT_REF
   ```

3. In [index.html](index.html), set `projectUrl` to the project URL and `anonKey` to its public anon key. The service-role credential belongs only in the Edge Function runtime.
4. Open `index.html` directly in a browser. The catalogue calls the Supabase Data API. The ranking calls the public Edge Function. Each section reports its own loading or error state.

## Verify the result

Open `https://YOUR_PROJECT_REF.supabase.co/functions/v1/popular-books` in a browser. A successful GET returns an array with `title`, `author`, and `borrow_count` for each book. Every loan counts once, including returned loans. Ties are ordered by title and then book ID.

| Expected rank with seed data | Author | Loans |
| --- | --- | ---: |
| The Guide | R K Narayan | 3 |
| The White Tiger | Aravind Adiga | 2 |
| Train to Pakistan | Khushwant Singh | 2 |

The catalogue should show **eight** titles. Check it while signed out. The SQL Editor runs with elevated privileges and can see rows that a visitor cannot. The [local verification output](screenshots/local-verification.png) records the six migration checks. The local browser test used PGlite and an HTTP adapter.

## Reservations and privacy

A signed-in member whose Auth ID matches a member record can reserve a title with an outstanding loan. The database prevents duplicate open reservations for the same member and title. When a copy returns, a trigger timestamps each waiting member's private reservation. The timestamp serves as an in-app notification. Staff can later close the request.

The [Edge Function](supabase/functions/popular-books/index.ts) calls a service-only SQL function that groups loans by book. The browser receives aggregate counts. For the original migration defects and design decisions, see the [assignment notes](notes.txt).

## Repository layout

| Path | Purpose |
| --- | --- |
| `migration.sql` | Corrected starter schema, seed data, public catalogue policy and original checks |
| `migration_002.sql` | Reservation rules, return notifications, popularity query and verification |
| `supabase/` | Edge Function source and deployment configuration |
| `index.html` | Catalogue and ranking UI with no build step |
| `screenshots/` | Local browser and database verification evidence |
| `notes.txt` | Assignment findings and outstanding deployment work |

## License

The [MIT License](LICENSE) covers Sai Kushal's original contributions. The starter SQL and seed material supplied for the X1 Racing assignment are excluded from that grant.
