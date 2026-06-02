// Heatspot — demo simulator (Section 10). Makes seeded heat "breathe" so the map
// looks alive during the small-community phase. GATED by DEMO_MODE — it only ever
// touches demo rows (is_seed = true) so real data is never affected.
//
// Deploy: `supabase functions deploy demo-simulator`
// Schedule every few minutes (see README). No-op unless DEMO_MODE = "true".

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const TAGS = ["pickup", "shooting", "6v6", "goalie", "wall_ball", "speed_work"];

Deno.serve(async (_req) => {
  if (Deno.env.get("DEMO_MODE") !== "true") {
    return json({ skipped: "DEMO_MODE is off" });
  }

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  // Pull active demo live contributions.
  const { data: active, error } = await supabase
    .from("contributions")
    .select("id, place_id, user_id")
    .eq("is_seed", true)
    .eq("kind", "live")
    .gt("expires_at", new Date().toISOString());

  if (error) return json({ error: error.message }, 500);
  const rows = active ?? [];
  if (rows.length === 0) return json({ note: "no active demo rows; run seed.sql" });

  // Expire ~1 random row (people leave).
  const leaving = rows[Math.floor(Math.random() * rows.length)];
  await supabase.from("contributions")
    .update({ expires_at: new Date().toISOString() })
    .eq("id", leaving.id);

  // Extend ~2 random rows (people stay longer) → keeps heat shifting.
  for (let i = 0; i < 2 && rows.length > 0; i++) {
    const r = rows[Math.floor(Math.random() * rows.length)];
    await supabase.from("contributions")
      .update({ expires_at: new Date(Date.now() + 45 * 60 * 1000).toISOString() })
      .eq("id", r.id);
  }

  // Spawn 1 new contribution at a random existing demo place, reusing a demo user
  // so we don't create unbounded auth users (a real contributor is anonymous anyway).
  const place = rows[Math.floor(Math.random() * rows.length)];
  const tag = TAGS[Math.floor(Math.random() * TAGS.length)];
  await supabase.from("contributions").insert({
    user_id: place.user_id,
    place_id: place.place_id,
    kind: "live",
    activity_tags: [tag],
    expires_at: new Date(Date.now() + (30 + Math.random() * 60) * 60 * 1000).toISOString(),
    visibility: "public_anon",
    is_seed: true,
  });

  return json({ ok: true, expired: 1, extended: 2, spawned: 1 });
});

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}
