create table if not exists public.countries (
  code text primary key,
  name text not null,
  currency_code text not null,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.states (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.countries(code),
  code text not null,
  name text not null,
  active boolean not null default true,
  unique(country_code, code)
);

create table if not exists public.cities (
  id uuid primary key default gen_random_uuid(),
  state_id uuid not null references public.states(id) on delete cascade,
  code text not null,
  name text not null,
  active boolean not null default true,
  unique(state_id, code)
);

create table if not exists public.vehicle_categories (
  code text primary key,
  display_name text not null,
  description text,
  fare_mode text not null default 'manual_review'
    check (fare_mode in ('regulated','market_estimate','manual_review')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.admin_audit_log (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references auth.users(id),
  action text not null,
  entity_type text not null,
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.countries enable row level security;
alter table public.states enable row level security;
alter table public.cities enable row level security;
alter table public.vehicle_categories enable row level security;
alter table public.admin_audit_log enable row level security;

create policy "public read active countries"
on public.countries for select using (active=true or public.is_admin());
create policy "admin manage countries"
on public.countries for all using (public.is_admin()) with check (public.is_admin());

create policy "public read active states"
on public.states for select using (active=true or public.is_admin());
create policy "admin manage states"
on public.states for all using (public.is_admin()) with check (public.is_admin());

create policy "public read active cities"
on public.cities for select using (active=true or public.is_admin());
create policy "admin manage cities"
on public.cities for all using (public.is_admin()) with check (public.is_admin());

create policy "public read active vehicle categories"
on public.vehicle_categories for select using (active=true or public.is_admin());
create policy "admin manage vehicle categories"
on public.vehicle_categories for all using (public.is_admin()) with check (public.is_admin());

create policy "admin read audit log"
on public.admin_audit_log for select using (public.is_admin());
create policy "admin insert audit log"
on public.admin_audit_log for insert with check (public.is_admin());

-- Seed categories as inactive-safe master records. Legal status is not implied.
insert into public.vehicle_categories(code,display_name,description,fare_mode)
values
('auto','Auto Rickshaw','Three-wheeler passenger transport','regulated'),
('taxi','Taxi','Motor cab / taxi; subtype-specific rules required','regulated'),
('bike_taxi','Bike Taxi','Enable only after local legal-status verification','manual_review'),
('bus','Bus','Stage carriage / service-specific schedules','regulated'),
('lorry','Lorry / Goods Vehicle','Commercial freight estimate unless statutory tariff applies','market_estimate'),
('other','Other','Requires explicit subtype and source','manual_review')
on conflict(code) do nothing;

insert into public.countries(code,name,currency_code)
values ('IN','India','INR')
on conflict(code) do nothing;

insert into public.states(country_code,code,name)
values ('IN','KL','Kerala')
on conflict(country_code,code) do nothing;
