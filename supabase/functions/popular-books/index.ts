const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Access-Control-Allow-Headers": "apikey, authorization, content-type",
  "Content-Type": "application/json",
};

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers });
  if (request.method !== "GET") {
    return Response.json({ error: "Use GET." }, { status: 405, headers: { ...headers, Allow: "GET, OPTIONS" } });
  }
  try {
    const url = Deno.env.get("SUPABASE_URL");
    const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !key) throw new Error("Missing database configuration");
    const response = await fetch(new URL("/rest/v1/rpc/popular_books", url), {
      method: "POST",
      headers: { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: "{}",
      signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) throw new Error(`Database returned ${response.status}`);
    return Response.json(await response.json(), { headers });
  } catch {
    return Response.json({ error: "Borrow counts are temporarily unavailable." }, { status: 503, headers });
  }
});
