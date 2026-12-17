-- FAIRGO Phase 2: support vehicle-specific fare formulae.
-- Apply after the Phase 1 schema.sql.
-- Existing fare_rules rows remain historical-compatible; new rules must specify formula_type.

alter table public.fare_rules
  add column if not exists fare_variant text not null default 'standard',
  add column if not exists formula_type text not null default 'per_km',
  add column if not exists minimum_fare numeric(12,2),
  add column if not exists minimum_distance_km numeric(10,3),
  add column if not exists distance_step_m integer,
  add column if not exists charge_per_step numeric(12,2),
  add column if not exists night_start time,
  add column if not exists night_end time,
  add column if not exists night_surcharge_enabled boolean not null default false,
  add column if not exists onward_only_extra_pct numeric(6,2) not null default 0,
  add column if not exists return_trip_required boolean not null default false,
  add column if not exists waiting_step_minutes integer,
  add column if not exists waiting_step_charge numeric(12,2),
  add column if not exists max_waiting_charge_per_day numeric(12,2),
  add column if not exists legal_status text not null default 'needs_review',
  add column if not exists verification_notes text,
  add column if not exists verified_by uuid references auth.users(id),
  add column if not exists supersedes_rule_id uuid references public.fare_rules(id);

alter table public.fare_rules
  drop constraint if exists fare_rules_formula_type_check;
alter table public.fare_rules
  add constraint fare_rules_formula_type_check
  check (formula_type in (
    'per_km',
    'distance_step',
    'per_km_minimum',
    'stage_carriage',
    'goods_quote',
    'manual_review'
  ));

alter table public.fare_rules
  drop constraint if exists fare_rules_legal_status_check;
alter table public.fare_rules
  add constraint fare_rules_legal_status_check
  check (legal_status in (
    'needs_review',
    'verified_current',
    'historical',
    'not_applicable',
    'market_estimate_only',
    'not_enabled'
  ));

create table if not exists public.fare_rule_audit (
  id uuid primary key default gen_random_uuid(),
  fare_rule_id uuid not null references public.fare_rules(id) on delete cascade,
  action text not null check (action in ('created','edited','approved','revoked','superseded')),
  old_values jsonb,
  new_values jsonb,
  actor_id uuid references auth.users(id),
  created_at timestamptz not null default now()
);
alter table public.fare_rule_audit enable row level security;

create policy "admins read fare rule audit"
on public.fare_rule_audit for select using (public.is_admin());

create policy "admins insert fare rule audit"
on public.fare_rule_audit for insert with check (public.is_admin());

-- Do not automatically approve imported or legacy records.
update public.fare_rules
set approved = false,
    legal_status = 'needs_review'
where legal_status is distinct from 'verified_current';

-- Recommended: create a dedicated reviewer/admin profile and grant access
-- only after identity and role checks are completed.
