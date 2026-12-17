create table if not exists public.trip_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  vehicle_category text not null,
  country_code text not null default 'IN',
  state_code text,
  city_code text,
  status text not null default 'active' check (status in ('active','completed','cancelled','needs_review')),
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  start_lat double precision,
  start_lng double precision,
  end_lat double precision,
  end_lng double precision,
  gps_distance_km numeric(12,4) not null default 0,
  waiting_minutes numeric(12,2) not null default 0,
  fare_result jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.trip_gps_points (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trip_sessions(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  recorded_at timestamptz not null,
  latitude double precision not null check(latitude between -90 and 90),
  longitude double precision not null check(longitude between -180 and 180),
  accuracy_m double precision,
  speed_mps double precision,
  accepted boolean not null default true,
  rejection_reason text,
  created_at timestamptz not null default now(),
  unique(trip_id, recorded_at, latitude, longitude)
);

create index if not exists trip_points_trip_time_idx
on public.trip_gps_points(trip_id, recorded_at);

alter table public.trip_sessions enable row level security;
alter table public.trip_gps_points enable row level security;

create policy "trip owner select sessions"
on public.trip_sessions for select using(user_id=auth.uid() or public.is_admin());
create policy "trip owner insert sessions"
on public.trip_sessions for insert with check(user_id=auth.uid());
create policy "trip owner update sessions"
on public.trip_sessions for update using(user_id=auth.uid()) with check(user_id=auth.uid());

create policy "trip owner select points"
on public.trip_gps_points for select using(user_id=auth.uid() or public.is_admin());
create policy "trip owner insert points"
on public.trip_gps_points for insert with check(
  user_id=auth.uid() and exists(
    select 1 from public.trip_sessions s
    where s.id=trip_id and s.user_id=auth.uid() and s.status='active'
  )
);

-- Do not grant client-side update/delete on GPS points. Accepted route evidence is append-only.
