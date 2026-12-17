create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  phone text,
  role text not null default 'passenger' check (role in ('passenger','admin','reviewer')),
  created_at timestamptz not null default now()
);

create table if not exists public.fare_rules (
  id uuid primary key default gen_random_uuid(),
  country_code text not null,
  state_code text,
  city_code text,
  vehicle_category text not null,
  currency text not null default 'INR',
  base_fare numeric(12,2) not null default 0 check (base_fare >= 0),
  included_km numeric(10,3) not null default 0 check (included_km >= 0),
  per_km numeric(12,2) not null default 0 check (per_km >= 0),
  waiting_per_min numeric(12,2) not null default 0 check (waiting_per_min >= 0),
  night_surcharge_pct numeric(6,2) not null default 0 check (night_surcharge_pct >= 0),
  fixed_fee numeric(12,2) not null default 0 check (fixed_fee >= 0),
  effective_from date not null,
  effective_to date,
  source_url text not null,
  source_title text,
  notification_reference text,
  verified_at timestamptz,
  approved boolean not null default false,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  check (effective_to is null or effective_to >= effective_from)
);

create index if not exists fare_rules_lookup_idx
on public.fare_rules(country_code,state_code,city_code,vehicle_category,approved,effective_from);

create table if not exists public.trips (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  vehicle_category text not null,
  start_lat double precision,
  start_lng double precision,
  end_lat double precision,
  end_lng double precision,
  distance_km numeric(10,3) not null default 0,
  started_at timestamptz not null,
  ended_at timestamptz,
  fare_result jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.fare_reports (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  trip_id uuid references public.trips(id) on delete set null,
  description text not null,
  status text not null default 'open',
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
alter table public.fare_rules enable row level security;
alter table public.trips enable row level security;
alter table public.fare_reports enable row level security;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles p where p.id=auth.uid() and p.role in ('admin','reviewer')) $$;

create policy "profile read own or admin" on public.profiles for select using (id=auth.uid() or public.is_admin());
create policy "profile insert own" on public.profiles for insert with check (id=auth.uid());
create policy "profile update own" on public.profiles for update using (id=auth.uid()) with check (id=auth.uid());
create policy "fare rules public approved read" on public.fare_rules for select using (approved=true or public.is_admin());
create policy "admin manage fare rules" on public.fare_rules for all using (public.is_admin()) with check (public.is_admin());
create policy "trip owner read" on public.trips for select using (user_id=auth.uid() or public.is_admin());
create policy "trip owner insert" on public.trips for insert with check (user_id=auth.uid());
create policy "trip owner update" on public.trips for update using (user_id=auth.uid()) with check (user_id=auth.uid());
create policy "report owner read" on public.fare_reports for select using (user_id=auth.uid() or public.is_admin());
create policy "report owner insert" on public.fare_reports for insert with check (user_id=auth.uid());
create policy "admin report update" on public.fare_reports for update using (public.is_admin()) with check (public.is_admin());

-- After creating an admin account and signing in once, run:
-- update public.profiles set role='admin' where email='YOUR_ADMIN_EMAIL';
