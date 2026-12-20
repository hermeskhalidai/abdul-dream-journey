-- ChobiTap referral bonus (2026-12-20, Abdul's decision).
--
-- Rule: free users get the base free_daily_limit (app_settings, 10/day)
-- PLUS 10 extra photos/day for every successful referral. A referral
-- succeeds when a NEW user joins via the referrer's invite link/QR and
-- completes signup; the app persists the referrer id before signup and
-- calls claim_referral() after first login.
--
-- Anti-abuse, all server-enforced here (never trust the client):
--   * one bonus per referred user, ever (unique referred_id);
--   * no self-referral;
--   * referred account must be new (auth account created <= 30 days ago,
--     so existing users cannot retro-claim each other; 30 days leaves
--     room for slow email confirmation before first login);
--   * referrer's account must be older than the referred account (you
--     cannot have invited someone who joined before you existed — this
--     also stops two existing users claiming each other both ways);
--   * both profiles must exist (signup actually completed);
--   * referrals rows can only be created by claim_referral (no direct
--     insert/update/delete grants; RLS select-own only).
-- If a referred user deletes their account the row cascades away and
-- the bonus drops — the bonus is for a real, present user.
--
-- Enforcement point: create_transfer (migrations 5/7, and any later
-- version) and my_usage_today already check public.free_daily_limit().
-- This migration redefines free_daily_limit() to return the CALLER's
-- effective limit (base + referral bonus), so both RPCs enforce/show
-- the bonus with no change to their bodies — deliberately, so this
-- file cannot clobber a concurrent create_transfer change (e.g. video
-- mime types in migration 8) regardless of run order. Premium users
-- are unlimited before the limit check, as before.
--
-- Safe to re-run. NOT YET RUN as of writing — run in Supabase SQL
-- editor after migrations 1-8.

-- ------------------------------------------------------------- table
create table if not exists public.referrals (
  id uuid primary key default gen_random_uuid(),
  referrer_id uuid not null references public.profiles (id) on delete cascade,
  referred_id uuid not null unique references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  check (referrer_id <> referred_id)
);

create index if not exists referrals_referrer_idx
  on public.referrals (referrer_id);

alter table public.referrals enable row level security;

drop policy if exists "referrals_select_involved" on public.referrals;
create policy "referrals_select_involved" on public.referrals
  for select to authenticated
  using (referrer_id = auth.uid() or referred_id = auth.uid());

revoke all on public.referrals from public, anon;
grant select on public.referrals to authenticated;
-- No insert/update/delete grant: only claim_referral (security definer)
-- writes rows.

-- ------------------------------------------------------------- limits
-- Base limit from app_settings (what free_daily_limit() used to return).
create or replace function public.base_free_daily_limit()
returns int
language sql stable security definer set search_path = public
as $$
  select coalesce(
    (select case when value ~ '^[0-9]+$' then value::int end
       from public.app_settings where key = 'free_daily_limit'),
    10)
$$;

-- +10 photos/day per successful referral credited to p_user.
create or replace function public.referral_bonus_per_day(p_user uuid)
returns int
language sql stable security definer set search_path = public
as $$
  select (count(*) * 10)::int
    from public.referrals
   where referrer_id = p_user
$$;

create or replace function public.effective_daily_limit(p_user uuid)
returns int
language sql stable security definer set search_path = public
as $$
  select public.base_free_daily_limit()
       + coalesce(public.referral_bonus_per_day(p_user), 0)
$$;

-- Caller-effective limit. create_transfer raises 'free_limit_reached'
-- when today's count reaches this; my_usage_today returns it as
-- daily_limit, so the send screen shows base+bonus automatically.
-- With no caller (dashboard/service context) it is just the base.
create or replace function public.free_daily_limit()
returns int
language sql stable security definer set search_path = public
as $$
  select case
           when auth.uid() is null then public.base_free_daily_limit()
           else public.effective_daily_limit(auth.uid())
         end
$$;

-- ------------------------------------------------------------- claim
-- Called by the referred user after signup/login with the referrer id
-- captured from the invite link/QR. Returns a status text instead of
-- raising for expected rejections, so the app can clear its pending id
-- on any definitive answer and retry only on transport/RPC errors.
create or replace function public.claim_referral(p_referrer_id uuid)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_my_created timestamptz;
  v_referrer_created timestamptz;
  v_inserted uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if p_referrer_id is null then
    return 'invalid_referrer';
  end if;
  if p_referrer_id = v_uid then
    return 'self';
  end if;

  -- One bonus per referred user, ever (also the unique constraint).
  if exists (select 1 from public.referrals where referred_id = v_uid) then
    return 'already_claimed';
  end if;

  -- Signup must be complete on both sides. Own profile may lag first
  -- login by moments (app creates it after auth), so that case is
  -- 'profile_pending': the app keeps the pending id and retries.
  if not exists (select 1 from public.profiles where id = v_uid) then
    return 'profile_pending';
  end if;
  if not exists (select 1 from public.profiles where id = p_referrer_id) then
    return 'invalid_referrer';
  end if;

  select created_at into v_my_created from auth.users where id = v_uid;
  select created_at into v_referrer_created from auth.users where id = p_referrer_id;
  if v_my_created is null or v_referrer_created is null then
    return 'invalid_referrer';
  end if;

  -- Only genuinely new users can be referred.
  if v_my_created < now() - interval '30 days' then
    return 'not_new_user';
  end if;

  -- The referrer must have existed before the referred user joined.
  if v_referrer_created >= v_my_created then
    return 'referrer_not_older';
  end if;

  insert into public.referrals (referrer_id, referred_id)
  values (p_referrer_id, v_uid)
  on conflict (referred_id) do nothing
  returning id into v_inserted;

  if v_inserted is null then
    return 'already_claimed';  -- lost a simultaneous-claim race
  end if;
  return 'claimed';
end $$;

-- ------------------------------------------------------------- stats
create or replace function public.my_referral_stats()
returns table (
  referral_count int,
  bonus_per_day int,
  base_limit int,
  effective_limit int,
  premium boolean
)
language plpgsql stable security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  return query
  select (select count(*)::int from public.referrals
           where referrer_id = auth.uid()),
         public.referral_bonus_per_day(auth.uid()),
         public.base_free_daily_limit(),
         public.effective_daily_limit(auth.uid()),
         public.has_premium(auth.uid());
end $$;

-- ------------------------------------------------------------- grants
revoke all on function
  public.base_free_daily_limit(),
  public.referral_bonus_per_day(uuid),
  public.effective_daily_limit(uuid),
  public.free_daily_limit(),
  public.claim_referral(uuid),
  public.my_referral_stats()
  from public, anon;
grant execute on function
  public.base_free_daily_limit(),
  public.referral_bonus_per_day(uuid),
  public.effective_daily_limit(uuid),
  public.free_daily_limit(),
  public.claim_referral(uuid),
  public.my_referral_stats()
  to authenticated;
