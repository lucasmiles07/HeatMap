-- Heatspot initial schema (Section 8).
-- Postgres + PostGIS. Run via `supabase db push` or psql (see README).

create extension if not exists postgis;
create extension if not exists "uuid-ossp";

-- ---------------------------------------------------------------------------
-- profiles  (1:1 with auth.users)
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
    id            uuid primary key references auth.users(id) on delete cascade,
    handle        text unique not null,
    display_name  text not null,
    avatar_url    text,
    settings      jsonb not null default jsonb_build_object(
                      'default_duration_minutes', 60,
                      'default_visibility', 'public_anon',
                      'low_key_by_default', false
                  ),
    created_at    timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- friendships  (directed rows; mutual accepted = close friends)
-- ---------------------------------------------------------------------------
create type friendship_status as enum ('pending', 'accepted', 'blocked');

create table if not exists public.friendships (
    id          uuid primary key default uuid_generate_v4(),
    user_id     uuid not null references public.profiles(id) on delete cascade,
    friend_id   uuid not null references public.profiles(id) on delete cascade,
    status      friendship_status not null default 'pending',
    created_at  timestamptz not null default now(),
    unique (user_id, friend_id),
    check (user_id <> friend_id)
);

-- ---------------------------------------------------------------------------
-- places  (pre-seeded real-world spots)
-- ---------------------------------------------------------------------------
create type place_type as enum ('field', 'park', 'gym', 'court', 'beach', 'other');

create table if not exists public.places (
    id          uuid primary key default uuid_generate_v4(),
    name        text not null,
    type        place_type not null default 'other',
    location    geography(Point, 4326) not null,
    radius_m    double precision not null default 200,
    region      text,
    is_seed     boolean not null default false,  -- demo separability (Section 10)
    created_at  timestamptz not null default now()
);
create index if not exists places_location_gix on public.places using gist (location);

-- ---------------------------------------------------------------------------
-- contributions  (time-boxed, place-bucketed, anonymous check-ins)
-- ---------------------------------------------------------------------------
create type contribution_kind as enum ('live', 'planned');
create type visibility_type   as enum ('public_anon', 'close_friends', 'hidden');

create table if not exists public.contributions (
    id                  uuid primary key default uuid_generate_v4(),
    user_id             uuid not null references public.profiles(id) on delete cascade,
    place_id            uuid not null references public.places(id) on delete cascade,
    quantized_location  geography(Point, 4326),    -- coarse grid; never exposed publicly
    kind                contribution_kind not null default 'live',
    activity_tags       text[] not null default '{}',
    pulse               text,
    label               text,
    start_at            timestamptz not null default now(),
    expires_at          timestamptz not null,
    scheduled_at        timestamptz,               -- planned only
    low_key             boolean not null default false,
    visibility          visibility_type not null default 'public_anon',
    threshold           int,                        -- planned interest threshold
    promoted            boolean not null default false, -- planned→live promotion done
    is_seed             boolean not null default false,
    created_at          timestamptz not null default now()
);
create index if not exists contributions_place_idx   on public.contributions (place_id);
create index if not exists contributions_active_idx  on public.contributions (expires_at);
create index if not exists contributions_kind_idx    on public.contributions (kind);
create index if not exists contributions_user_idx    on public.contributions (user_id);

-- ---------------------------------------------------------------------------
-- interests  (RSVP / "tap interested")
-- ---------------------------------------------------------------------------
create table if not exists public.interests (
    id               uuid primary key default uuid_generate_v4(),
    contribution_id  uuid not null references public.contributions(id) on delete cascade,
    user_id          uuid not null references public.profiles(id) on delete cascade,
    created_at       timestamptz not null default now(),
    unique (contribution_id, user_id)
);
create index if not exists interests_contribution_idx on public.interests (contribution_id);

-- ---------------------------------------------------------------------------
-- App config (k-anonymity threshold etc.) — single-row table.
-- ---------------------------------------------------------------------------
create table if not exists public.app_config (
    id            int primary key default 1,
    k_anonymity   int not null default 3,
    check (id = 1)
);
insert into public.app_config (id, k_anonymity) values (1, 3)
on conflict (id) do nothing;
