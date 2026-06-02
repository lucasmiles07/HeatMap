# Heatspot

An anonymous, real-time heat map of real-world places — "where is everyone right now?" —
starting with the Washington / Mercer Island lacrosse community.

Native iOS (SwiftUI, iOS 17+) · Google Maps SDK · Supabase (Postgres + PostGIS, Auth,
Realtime, RLS, Edge Functions).

> **Status:** Milestones 1–3 are implemented end-to-end (project skeleton, map + heat
> layers, Supabase schema/RLS/seed) plus navigable scaffolds of all five tabs. See
> [DECISIONS.md](DECISIONS.md) for scope and assumptions, and the build milestones in the
> project brief for what's next.

---

## What you need

| Tool | Version | Notes |
| --- | --- | --- |
| macOS + Xcode | 15+ (iOS 17 SDK) | Required to build/run the app. |
| [XcodeGen](https://github.com/yonyz/XcodeGen) | latest | Generates the `.xcodeproj`. `brew install xcodegen` |
| Supabase account | — | Free tier is fine. |
| [Supabase CLI](https://supabase.com/docs/guides/cli) | latest | `brew install supabase/tap/supabase` |
| Google Cloud account | — | For a Maps SDK for iOS API key. |

Dependencies are managed with **Swift Package Manager** (resolved automatically by Xcode):
`GoogleMaps`, `GoogleMapsUtils`, and `supabase-swift`. No CocoaPods required.

---

## 1. Generate and open the Xcode project

```bash
cd "Heat Spot"
brew install xcodegen          # if you don't have it
xcodegen generate              # creates Heatspot.xcodeproj from project.yml
open Heatspot.xcodeproj
```

In Xcode, let SPM resolve packages (File → Packages → Resolve), then set your **Signing
Team** under the Heatspot target → Signing & Capabilities. "Sign in with Apple" is already
declared in the entitlements; enable it on your App ID in the Apple Developer portal.

> The app **runs immediately in demo mode** with no backend or keys — you'll see seeded
> heat over Mercer Island. Add the keys below to go live.

---

## 2. App secrets (`Secrets.plist`)

```bash
cp Heatspot/Config/Secrets.example.plist Heatspot/Config/Secrets.plist
```

Fill in `Secrets.plist` (git-ignored):

| Key | Where to get it |
| --- | --- |
| `SUPABASE_URL` | Supabase → Project Settings → API → Project URL |
| `SUPABASE_ANON_KEY` | Supabase → Project Settings → API → `anon` public key |
| `GOOGLE_MAPS_API_KEY` | See step 4 |
| `K_ANONYMITY` | Anonymity threshold (default `3`) |
| `DEMO_MODE` | `true` keeps seeded demo behavior on |

With `SUPABASE_URL` + `SUPABASE_ANON_KEY` set and `DEMO_MODE` = `false`, the app talks to
your real backend. Without them it stays in demo mode.

> **Tip:** XcodeGen captures the file list when it runs. If you create `Secrets.plist`
> *after* `xcodegen generate`, re-run `xcodegen generate` (or drag the file into the
> Heatspot target in Xcode) so it's bundled. The cleanest order is: copy `Secrets.plist`
> **first**, then generate.

---

## 3. Supabase setup (schema, RLS, seed)

Create a project at [supabase.com](https://supabase.com), then:

**1. Run the schema (one paste).** Dashboard → **SQL Editor** → New query → paste the
contents of [`Supabase/setup.sql`](Supabase/setup.sql) → **Run**. This creates every table,
all RLS policies, the SECURITY DEFINER RPCs, realtime fan-out, and seeds the **real places**
(no fake users/heat/events — all activity is created by real users at runtime).

**2. Enable anonymous sign-ins.** Dashboard → **Authentication → Sign In / Providers**
(or **Settings**) → turn on **Allow anonymous sign-ins**. This powers the one-tap "Get
started" auth. *(Sign in with Apple: enable the Apple provider here once you have an Apple
Developer account.)*

That's it — realtime is enabled by `setup.sql` (it adds `activity_pulse` to the
`supabase_realtime` publication). Alternatively, apply `Supabase/migrations/*.sql` in order
via the Supabase CLI (`supabase db push`) or `psql` if you prefer.

### Edge functions (optional but recommended)

```bash
supabase functions deploy expire-contributions   # promotes planned→live, GCs expired
supabase functions deploy demo-simulator          # makes seeded heat "breathe" (DEMO_MODE)
supabase secrets set DEMO_MODE=true               # for the simulator
```

Schedule them (every minute / few minutes) with pg_cron or Supabase Scheduled Functions —
see the Supabase docs for "scheduling functions".

---

## 4. Google Maps iOS key

1. [Google Cloud Console](https://console.cloud.google.com/) → create/select a project.
2. Enable **Maps SDK for iOS**.
3. APIs & Services → Credentials → **Create credentials → API key**.
4. Restrict the key to iOS apps with bundle id `com.heatspot.app` (recommended).
5. Put it in `Secrets.plist` as `GOOGLE_MAPS_API_KEY`.

Without a key the map shows a friendly "Add your Google Maps key" placeholder; the rest of
the app still works.

---

## TestFlight

The app is a real, archivable build with no fake data. Shipping to TestFlight requires an
**Apple Developer Program** membership ($99/yr):

1. Enroll at [developer.apple.com](https://developer.apple.com), then in Xcode set your
   **Team** on the Heatspot target (Signing & Capabilities).
2. Register the bundle id `com.heatspot.app`; the **Sign in with Apple** capability is
   already declared (enable the Apple provider in Supabase Auth too).
3. **Product → Archive** → distribute to **App Store Connect / TestFlight**.
4. Add your friends as internal testers in App Store Connect.

Push notifications (friend joins, nearby active, RSVP) also need the Developer account
(an APNs auth key) plus the server triggers — see the notifications notes in
[DECISIONS.md](DECISIONS.md). Local event reminders work today without any of that.

## Project layout

```
Heatspot/
  App/            HeatspotApp.swift, RootTabView.swift (5-tab shell)
  Config/         Environment.swift, Secrets.example.plist
  DesignSystem/   Theme, Colors, Typography, Components (Pill/Chip/Card/BottomSheet)
  Models/         Place, Contribution, PlannedEvent, Profile, Friendship, HeatAggregate…
  Services/       Supabase, Auth, Location, Heat, Friends, Contribution (+ Demo impls)
  Features/       Map, Now, Planned, Create, You, Onboarding (View + ViewModel each)
    Map/          GoogleMapView, HeatLayer, PillMarker, MapStyle+{light,dark}.json
Supabase/
  migrations/     0001_init.sql, 0002_functions.sql, 0003_rls.sql
  seed.sql
  functions/      expire-contributions/, demo-simulator/
project.yml       XcodeGen spec
```

---

## Privacy model (non-negotiable — see brief §4)

- A place shows public heat only with **≥ K distinct active contributors** (default 3).
- Public APIs return **aggregates only** — never user ids or precise coordinates.
- A name appears **only** for a mutual accepted close friend who is actively present and
  whose visibility allows it — and only **place-level**.
- Contributing is **opt-in, time-boxed, and auto-expiring**; **low-key** sessions don't
  inflate public heat.

These are enforced in the database (RLS + `SECURITY DEFINER` aggregate RPCs) and re-checked
in the client. See [DECISIONS.md](DECISIONS.md) for details.
