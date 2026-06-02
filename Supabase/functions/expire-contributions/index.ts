// Heatspot — scheduled expiry & promotion (Section 7).
// Deploy: `supabase functions deploy expire-contributions`
// Schedule (e.g. every minute) with pg_cron or Supabase scheduled functions — see README.
//
// Responsibilities:
//   1. Promote planned events whose scheduled_at has arrived (blue → red, Section 7).
//   2. Garbage-collect long-expired contributions to keep the table small.
// Expiry itself is implicit (queries filter expires_at > now()), so the heat "cools"
// automatically and Realtime reflects the change.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

Deno.serve(async (_req) => {
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  // 1) Promote due planned events.
  const { data: due, error: dueErr } = await supabase
    .from("contributions")
    .select("id")
    .eq("kind", "planned")
    .eq("promoted", false)
    .lte("scheduled_at", new Date().toISOString());

  if (dueErr) return json({ error: dueErr.message }, 500);

  let promoted = 0;
  for (const row of due ?? []) {
    const { error } = await supabase.rpc("promote_contribution", {
      contribution_id: row.id,
    });
    if (!error) promoted++;
  }

  // 2) GC contributions expired more than a day ago.
  const cutoff = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
  const { count } = await supabase
    .from("contributions")
    .delete({ count: "exact" })
    .lt("expires_at", cutoff);

  return json({ promoted, gc: count ?? 0 });
});

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}
