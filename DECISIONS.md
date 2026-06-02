# Decisions & Assumptions

This log records choices made where the brief left something open, plus assumptions to
confirm. (Brief §0: "pick the simplest option that satisfies the spec and note your
assumption.")

## Environment / build
- **This machine has no full Xcode** — only the Swift command-line toolchain, no iOS SDK
  or simulator. The project therefore could **not** be compiled or run here. It is written
  to build in Xcode 15+ on a Mac with the iOS 17 SDK. Verify with a real `xcodebuild` /
  Xcode run. (Per agreement with the owner.)
- **Scope so far: Milestones 1–3** (skeleton, map + heat layers, Supabase schema/RLS/seed)
  built end-to-end, plus functional scaffolds of all five tabs so the app is navigable.
  Milestones 4–9 are stubbed with clear extension points and noted in code comments.

## Project generation
- **XcodeGen `project.yml`** instead of a committed `.xcodeproj` (owner's choice). The
  `.xcodeproj` is git-ignored and regenerated with `xcodegen generate`. This avoids a
  fragile hand-written `project.pbxproj`.

## Build / bundling gotcha (resolved)
- **XcodeGen has no target-level `resources:` key** — resources are `sources` entries with
  `buildPhase: resources`. `Secrets.plist` (and `Secrets.example.plist`) are excluded from
  the `Heatspot` folder glob and re-added as explicit `buildPhase: resources` source
  entries (`Secrets.plist` marked `optional: true` since it's git-ignored). Verified the
  built `.app` bundle contains `Secrets.plist` with the key via a real `xcodebuild`.

## UX overhaul (intuitiveness pass)
- **Shared `DemoStore`** (in-memory, `@MainActor`) backs the demo Heat/Contribution
  services so creating an event or joining a hotspot updates the map + lists *live*. When
  Supabase lands, the `Supabase*` services replace it with no view changes. Service
  protocols are now `@MainActor` (everything consuming them is main-isolated).
- **Every tap opens a sheet:** pills (markers) and a new `didTapAt` handler resolve to the
  nearest place, so tapping a heat blob — not just a pill — opens the detail sheet.
- **Create** now supports any future date/time (date+time picker in "Plan for later"),
  notes, expected attendance, and a public/private toggle. `NewContribution` gained
  `notes`, `expectedAttendance`, and uses `visibility` for public/private.
  ⚠️ **TODO when wiring Supabase:** `create_contribution` SQL (migration 0002) does NOT yet
  accept `notes` / `expected_attendance` — add those params before switching off demo mode,
  or the live RPC call will fail.
- **Profiles kept minimal** per owner steer (value is "where is everyone", not social):
  one optional setup screen (photo via PhotosPicker, interests, short bio, join/host/both),
  persisted to `UserDefaults` in `DemoAuthService`. Avatar held as local `Data` for now.
- **Onboarding** reduced to a single value screen (<10s) → optional profile setup, gated by
  `@AppStorage("hasOnboarded")` via `RootView`. `AppRouter` lets any screen switch tabs
  (e.g. empty-state "Create" CTAs, the map's Create button).

## Real MVP (Supabase, no demo data)
- **All demo/mock data removed.** `DemoStore`/`DemoData`/`Demo*Service` deleted; the app is
  Supabase-only. No backend configured → empty/"No active spots yet" states, never fake data.
- **Auth: anonymous by default** (`signInAnonymously`, one tap, no account) — chosen because
  the owner isn't enrolled in the Apple Developer Program yet, and it's the lowest-friction
  fit for "where is everyone". **Sign in with Apple** is wired (`signInWithIdToken`) and turns
  on once enrolled + the Apple provider is enabled in Supabase. Requires **Anonymous sign-ins
  enabled** in the Supabase dashboard.
- **Realtime via `activity_pulse`** (migration 0005): realtime respects RLS, and
  `contributions` RLS hides others' rows, so subscribing to it gives no cross-user updates.
  A public timestamp row bumped by triggers is broadcast to everyone; clients re-fetch the
  k-anonymized aggregates on each tick. Coarse but correct + privacy-safe.
- **Migration 0004** added profile fields (bio/interests/intent), event fields
  (notes/expected_attendance), and updated `create_contribution` accordingly (resolves the
  earlier TODO). `Supabase/setup.sql` concatenates 0001–0005 + seed for one-paste install.
- **Seed = real places only.** No fake users, contributions, events, or "people here" counts.
- **Notifications:** local event reminders + permission screen + settings toggles ship now;
  the three remote types (friend joins / nearby active / RSVP) are captured as prefs and
  fire once APNs + server triggers exist (needs Apple Developer account).
- **TestFlight** blocked only on Apple Developer enrollment; build is otherwise archivable.

## Architecture
- **Services are protocol-based with Demo + Live (Supabase) implementations**, chosen by
  `ServiceContainer` based on config. When Supabase isn't configured (or `DEMO_MODE`),
  the app runs entirely on in-memory **demo data** so the map is alive on first run with
  zero backend (Brief §10). This also makes previews and SwiftUI canvas work offline.
- **View models are injected the real service in `onAppear`/`task`** via a `configure(...)`
  call, because `@EnvironmentObject` isn't available at `@StateObject` init time. VMs
  start with a demo service as a safe default.
- The Supabase **RPC/Realtime call sites follow `supabase-swift` v2 conventions**
  (`client.rpc(_:params:)`, `client.channel(_:)`). They are isolated to the `Supabase*`
  service classes; if you pin a different SDK major, adjust only those files.

## Privacy / k-anonymity (Brief §4 — hard rules)
- Public heat is exposed **only** through `SECURITY DEFINER` RPCs (`get_place_heat`,
  `get_planned`) that return safe aggregates. RLS on `contributions` denies reading other
  users' rows except a **mutual accepted close friend with `visibility = close_friends`**.
- `get_place_heat` **emits no row for sub-K places** (default K = 3 from `app_config`), and
  the client re-checks `meets_k_anonymity` before drawing heat/pills (defense in depth).
- **Low-key** contributions are excluded from the public distinct-contributor count and
  **cap displayed intensity at 0.5** (interpretation of "cap/fade", §4). They still count
  for the owner and could count toward close-friends overlays.
- Stored location is **quantized client-side (~110 m grid)** and bucketed to a place
  server-side; precise coordinates are never returned to other users.

## Auth / location
- **Sign in with Apple** is the auth method (default per brief). Wiring the Apple token →
  Supabase session is Milestone 7; a `DemoAuthService` keeps the app usable now.
- **Location: When-In-Use, one-shot, no background streaming** (battery + privacy, §13).
  Used to center the map and resolve the nearest place when creating.

## Time options (Create)
- `Now` is treated as a **live 1-hour** box; `30min`/`1h` map to their durations;
  `Tonight` = 5 hours. Planned (future custom time) creation arrives in Milestone 5; the
  Create tab currently posts **live** contributions.

## Heat intensity model
- Intensity = `min(1, live_count / 8) * max(0.3, avg_fraction_of_life_remaining)`, so heat
  scales with contributor count and **cools with recency** (§7). Tunable in
  `get_place_heat`.

## Demo data
- Seeded **places are real** (`is_seed = false`); seeded **contributions are
  `is_seed = true`** and demo auth users use `demo+...@heatspot.app`, so all demo data is
  wipeable before launch (§10). The `demo-simulator` edge function only touches `is_seed`
  rows and only runs when `DEMO_MODE=true`.
- Island Crest Park is intentionally seeded with **1 contributor (below K)** to prove
  sub-K places render nothing publicly.

## Open questions for the owner
- Mockup images weren't included in the brief paste — styling follows the **text design
  spec**. Share the PNGs for a closer pixel pass.
- Confirm Google Maps SDK major (pinned `9.x`) and `supabase-swift` major (pinned `2.x`)
  are acceptable, or specify versions.
- Confirm phone-number sign-in is **not** wanted (brief defaults to Apple only).
