-- ChobiTap improvements (2026-12-21). Run after migrations 1-11.
-- Safe to re-run in the SQL editor.
--
-- 1. Referral cap + active-only bonus:
--    * app_settings.referral_daily_cap (default 50, admin-settable).
--      Effective free limit = min(base + referral bonus, cap).
--      A per-user daily_limit_override (migration 10) still replaces
--      the total uncapped: it is an explicit admin decision for that
--      one user, not referral earnings.
--    * The +10/day bonus now counts only referred users who have
--      actually used the app: at least one transfer sent
--      (transfers.sender_id) or received (transfer_recipients).
--      A claimed-but-never-active referral earns nothing yet; the
--      bonus appears automatically once they send/receive.
--    * my_referral_stats gains active_referral_count + referral_cap
--      (appended columns; existing columns keep name/order/meaning,
--      except bonus_per_day/effective_limit now follow the rules
--      above). referral_count stays the total claimed.
-- 2. Phone-search rate limit: 20 searches/hour/user, server-enforced
--    in search_profile_by_phone via public.search_attempts (no phone
--    numbers stored, only who searched when). Over the limit raises
--    'search_rate_limited'. The table is RPC-only: RLS on, no
--    policies, no grants to authenticated/anon.
-- 7. File expiry setting: app_settings.file_expiry_days (default 14,
--    admin-settable; was a hard-coded 30). create_transfer stamps
--    expires_at = now() + setting. cleanup_expired_transfers expires
--    a transfer at whichever comes first: its stamped expires_at, or
--    created_at + current setting — so shortening the setting frees
--    storage from existing files too, while lengthening it never
--    keeps a file longer than promised when it was sent.
-- 10. Premium: approve_payment still extends +30 days from
--    max(now, current expiry), but no longer downgrades an unlimited
--    grant (is_premium with premium_until null) to 30 days.
--    admin_set_premium: p_days > 0 extend (unlimited stays
--    unlimited), p_days = 0 revoke (unchanged), p_days = null now
--    means grant unlimited (previously 'invalid_days'; no existing
--    caller passes null, so this is backward compatible).
--    Owner/admin is unlimited via has_premium (migration 2, is_admin
--    branch) — unchanged and re-verified, not redefined here.
-- 6. admin_storage_usage(): admin-only storage meter for bucket
--    'photos' (file count, total bytes, 1 GiB free-plan limit).
-- 11. CSV export data: admin_list_users / admin_list_payments gain
--    appended columns (email + usage/referral/ban fields for users,
--    payer email for payments) and a 1000-row limit. Existing
--    columns keep name/order, so current app builds keep working.
--
-- Enforcement points are unchanged: create_transfer and
-- my_usage_today already read free_daily_limit() ->
-- effective_daily_limit(), so cap + active-bonus apply there with no
-- client change. create_transfer is redefined below only to stamp
-- expires_at from the setting (body otherwise identical to
-- migration 10).

-- ------------------------------------------------------------- settings
insert into public.app_settings (key, value) values
  ('referral_daily_cap', '50'),
  ('file_expiry_days', '14')
on conflict (key) do nothing;

-- Referral cap from app_settings (default 50). A stored 0 is honoured
-- (effective limit 0); only a missing/malformed value falls back.
create or replace function public.referral_daily_cap()
returns int
language sql stable security definer set search_path = public
as $$
  select coalesce(
    (select case when value ~ '^[0-9]+$' then value::int end
       from public.app_settings where key = 'referral_daily_cap'),
    50)
$$;

-- File lifetime in days from app_settings (default 14, sane 1..3650;
-- the admin RPC below restricts writes to 1..365).
create or replace function public.file_expiry_days()
returns int
language sql stable security definer set search_path = public
as $$
  select coalesce(
    (select case when value ~ '^[0-9]+$'
                  and value::int between 1 and 3650
                 then value::int end
       from public.app_settings where key = 'file_expiry_days'),
    14)
$$;

create or replace function public.admin_set_referral_cap(p_cap int)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  if p_cap is null or p_cap < 0 or p_cap > 10000 then
    raise exception 'invalid_cap';
  end if;
  insert into public.app_settings (key, value, updated_at)
  values ('referral_daily_cap', p_cap::text, now())
  on conflict (key) do update
    set value = excluded.value, updated_at = now();
end $$;

create or replace function public.admin_set_file_expiry_days(p_days int)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  if p_days is null or p_days < 1 or p_days > 365 then
    raise exception 'invalid_expiry_days';
  end if;
  insert into public.app_settings (key, value, updated_at)
  values ('file_expiry_days', p_days::text, now())
  on conflict (key) do update
    set value = excluded.value, updated_at = now();
end $$;

-- ------------------------------------------- 1. referral cap + active
-- A referred user is "active" once they have sent or received at
-- least one transfer (any status; the rows persist after the file is
-- deleted, so an earned bonus does not drop when files expire).
create or replace function public.referral_active_count(p_user uuid)
returns int
language sql stable security definer set search_path = public
as $$
  select count(*)::int
    from public.referrals r
   where r.referrer_id = p_user
     and (exists (select 1 from public.transfers t
                   where t.sender_id = r.referred_id)
          or exists (select 1 from public.transfer_recipients tr
                      where tr.recipient_id = r.referred_id))
$$;

-- +10/day per ACTIVE referral (migration 9 counted every claim).
create or replace function public.referral_bonus_per_day(p_user uuid)
returns int
language sql stable security definer set search_path = public
as $$ select public.referral_active_count(p_user) * 10 $$;

-- min(base + bonus, cap); per-user override replaces the total.
create or replace function public.effective_daily_limit(p_user uuid)
returns int
language sql stable security definer set search_path = public
as $$
  select coalesce(
    (select daily_limit_override from public.profiles where id = p_user),
    least(public.base_free_daily_limit()
            + coalesce(public.referral_bonus_per_day(p_user), 0),
          public.referral_daily_cap()))
$$;

-- Appended columns require drop + recreate (return type changes).
drop function if exists public.my_referral_stats();
create function public.my_referral_stats()
returns table (
  referral_count int,
  bonus_per_day int,
  base_limit int,
  effective_limit int,
  premium boolean,
  active_referral_count int,
  referral_cap int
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
         public.has_premium(auth.uid()),
         public.referral_active_count(auth.uid()),
         public.referral_daily_cap();
end $$;

-- ------------------------------------------- 2. phone search rate limit
create table if not exists public.search_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists search_attempts_user_created_idx
  on public.search_attempts (user_id, created_at desc);

alter table public.search_attempts enable row level security;
-- No policies and no grants: only the SECURITY DEFINER RPC below
-- (running as owner) reads/writes this table. Nobody can read who
-- searched, and nobody can delete their own attempts to reset it.
revoke all on public.search_attempts from public, anon, authenticated;

-- Exact phone search (migration 3), now rate-limited to 20/hour per
-- user. Rate-limited calls raise 'search_rate_limited' and are not
-- recorded, so the window slides from the recorded attempts.
-- p_phone is never stored.
create or replace function public.search_profile_by_phone(p_phone text)
returns table (id uuid, display_name text, avatar_url text)
language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_recent int;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  -- Serialize one user's searches so parallel calls cannot all pass
  -- the count check before any of them inserts.
  perform pg_advisory_xact_lock(hashtext('search:' || v_uid::text));
  select count(*)::int into v_recent
    from public.search_attempts
   where user_id = v_uid
     and created_at > now() - interval '1 hour';
  if v_recent >= 20 then
    raise exception 'search_rate_limited';
  end if;
  insert into public.search_attempts (user_id) values (v_uid);
  -- Housekeeping: attempts older than a day can never matter again.
  delete from public.search_attempts
   where user_id = v_uid
     and created_at < now() - interval '1 day';
  return query
  select p.id, p.display_name, p.avatar_url
    from public.profiles p
   where p.phone = p_phone and p.id <> v_uid
   limit 1;
end $$;

-- ------------------------------------------------- 7. expiry setting
-- Column default matches the new 14-day default for any direct
-- insert; create_transfer below is the authority and stamps the
-- admin-configured value on every app transfer.
alter table public.transfers
  alter column expires_at set default (now() + interval '14 days');

-- Migration 10 body + expires_at stamped from file_expiry_days().
create or replace function public.create_transfer(
  p_storage_path text,
  p_file_name text,
  p_mime_type text,
  p_size_bytes bigint,
  p_recipient_ids uuid[],
  p_duration_ms bigint default null
)
returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_recipients uuid[];
  v_bad uuid;
  v_transfer_id uuid;
  v_used int;
  v_is_video boolean;
  v_max_bytes bigint;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if public.is_banned(v_uid) then
    raise exception 'account_banned';
  end if;
  if p_storage_path is null
     or p_storage_path not like v_uid::text || '/%'
     or p_storage_path like '%..%'
     or char_length(p_storage_path) > 500 then
    raise exception 'invalid_storage_path';
  end if;
  if p_file_name is null or char_length(btrim(p_file_name)) = 0 then
    raise exception 'invalid_file_name';
  end if;
  if p_mime_type is null
     or (p_mime_type not like 'image/%' and p_mime_type not like 'video/%') then
    raise exception 'invalid_mime_type';
  end if;
  v_is_video := p_mime_type like 'video/%';
  v_max_bytes := case when v_is_video then 524288000 else 52428800 end;
  if p_size_bytes is null or p_size_bytes <= 0 or p_size_bytes > v_max_bytes then
    raise exception 'invalid_size';
  end if;
  if p_duration_ms is not null
     and (p_duration_ms < 0 or p_duration_ms > 86400000) then
    raise exception 'invalid_duration';
  end if;

  -- Idempotent retry: same sender + same path = same transfer
  -- (migration 7 behaviour, unchanged).
  select id into v_transfer_id
    from public.transfers
   where sender_id = v_uid
     and storage_path = p_storage_path;
  if v_transfer_id is not null then
    return v_transfer_id;
  end if;

  select array_agg(distinct r) into v_recipients
  from unnest(coalesce(p_recipient_ids, array[]::uuid[])) as r
  where r is not null;
  if v_recipients is null or cardinality(v_recipients) = 0 then
    raise exception 'no_recipients';
  end if;
  if v_uid = any (v_recipients) then
    raise exception 'cannot_send_to_self';
  end if;

  select r into v_bad
  from unnest(v_recipients) as r
  where not public.can_send_to(r)
  limit 1;
  if v_bad is not null then
    raise exception 'recipient_not_allowed';
  end if;

  -- Free daily limit: one transfer = one slot, photo or video alike.
  -- free_daily_limit() is this user's effective limit (override, or
  -- min(base + active-referral bonus, referral cap)).
  if not public.has_premium(v_uid) then
    select count(*)::int into v_used
    from public.transfers
    where sender_id = v_uid
      and created_at >= (date_trunc('day', now() at time zone 'Asia/Dhaka')
                           at time zone 'Asia/Dhaka');
    if v_used + 1 > public.free_daily_limit() then
      raise exception 'free_limit_reached';
    end if;
  end if;

  insert into public.transfers
    (sender_id, storage_path, file_name, mime_type, size_bytes,
     duration_ms, status, expires_at)
  values
    (v_uid, p_storage_path, p_file_name, p_mime_type, p_size_bytes,
     case when v_is_video then p_duration_ms else null end, 'uploading',
     now() + make_interval(days => public.file_expiry_days()))
  on conflict (storage_path) do nothing
  returning id into v_transfer_id;

  if v_transfer_id is null then
    select id into v_transfer_id
      from public.transfers
     where sender_id = v_uid
       and storage_path = p_storage_path;
    if v_transfer_id is null then
      raise exception 'storage_path_conflict';
    end if;
    return v_transfer_id;
  end if;

  insert into public.transfer_recipients (transfer_id, recipient_id, status)
  select v_transfer_id, r, 'sent' from unnest(v_recipients) as r;

  return v_transfer_id;
end $$;

-- Expire at min(stamped expires_at, created_at + current setting);
-- stale never-finished uploads still go after 1 day. Returns storage
-- paths for the caller to remove from the bucket (unchanged contract;
-- src/lib/transfers.ts cleanupExpiredTransfers needs no change).
create or replace function public.cleanup_expired_transfers()
returns setof text
language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  -- Housekeeping piggyback: search attempts older than a day.
  delete from public.search_attempts
   where created_at < now() - interval '1 day';
  return query
  update public.transfers
     set deleted_at = now()
   where deleted_at is null
     and (expires_at < now()
          or created_at + make_interval(days => public.file_expiry_days()) < now()
          or (status = 'uploading' and created_at < now() - interval '1 day'))
  returning storage_path;
end $$;

-- ---------------------------------------------------------- 10. premium
-- Approve: +30 days from max(now, current expiry). An unlimited
-- grant (is_premium, premium_until null) stays unlimited — approving
-- a payment must never shorten it. Admin/owner is premium via
-- is_admin regardless (has_premium, migration 2).
create or replace function public.approve_payment(p_id uuid)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_user_id uuid;
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  update public.payment_requests
     set status = 'approved', reviewed_at = now(), reviewed_by = auth.uid()
   where id = p_id and status = 'pending'
  returning user_id into v_user_id;
  if v_user_id is null then
    raise exception 'payment_not_pending';
  end if;
  update public.profiles
     set is_premium = true,
         premium_until = case
           when is_premium and premium_until is null then null
           else greatest(coalesce(premium_until, now()), now())
                + interval '30 days'
         end
   where id = v_user_id;
end $$;

-- p_days > 0: grant/extend by that many days from max(now, current
--   expiry); an unlimited grant stays unlimited.
-- p_days = null: grant unlimited (is_premium, premium_until null).
-- p_days = 0: revoke. Admin cannot revoke self (owner stays
--   premium; is_admin is never touched here).
create or replace function public.admin_set_premium(p_user_id uuid, p_days int)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  if p_days is not null and (p_days < 0 or p_days > 3650) then
    raise exception 'invalid_days';
  end if;
  if p_days = 0 and p_user_id = auth.uid() then
    raise exception 'cannot_revoke_self';
  end if;
  if p_days is null then
    update public.profiles
       set is_premium = true, premium_until = null
     where id = p_user_id;
  elsif p_days > 0 then
    update public.profiles
       set is_premium = true,
           premium_until = case
             when is_premium and premium_until is null then null
             else greatest(coalesce(premium_until, now()), now())
                  + make_interval(days => p_days)
           end
     where id = p_user_id;
  else
    update public.profiles
       set is_premium = false, premium_until = null
     where id = p_user_id;
  end if;
  if not found then
    raise exception 'user_not_found';
  end if;
end $$;

-- --------------------------------------------------- 6. storage meter
-- Admin-only. limit_bytes is the Supabase free-plan 1 GiB; it is a
-- display reference, not enforced here (uploads fail at the plan cap
-- regardless). total_bytes sums storage.objects metadata size for
-- bucket 'photos'; objects without a size count as 0 bytes.
create or replace function public.admin_storage_usage()
returns table (
  bucket_id text,
  file_count bigint,
  total_bytes bigint,
  limit_bytes bigint,
  percent_used numeric
)
language plpgsql stable security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  return query
  select 'photos'::text,
         count(*)::bigint,
         coalesce(sum(case
                        when o.metadata ->> 'size' ~ '^[0-9]+$'
                        then (o.metadata ->> 'size')::bigint
                        else 0
                      end), 0)::bigint,
         1073741824::bigint,
         round(coalesce(sum(case
                              when o.metadata ->> 'size' ~ '^[0-9]+$'
                              then (o.metadata ->> 'size')::bigint
                              else 0
                            end), 0)::numeric
               * 100 / 1073741824, 2)
    from storage.objects o
   where o.bucket_id = 'photos';
end $$;

-- ------------------------------------------------- 11. CSV export data
-- Appended columns only; drop + recreate for the return-type change.
drop function if exists public.admin_list_users();
create function public.admin_list_users()
returns table (
  id uuid, display_name text, avatar_url text, phone text,
  is_admin boolean, is_premium boolean, premium_until timestamptz,
  email text, is_banned boolean, ban_reason text,
  daily_limit_override int, effective_limit int, used_today int,
  referral_count int, active_referral_count int,
  joined_at timestamptz, last_sign_in_at timestamptz
)
language plpgsql stable security definer set search_path = public
as $$
declare
  v_day_start timestamptz :=
    date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka';
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  return query
  select p.id, p.display_name, p.avatar_url, p.phone,
         p.is_admin, p.is_premium, p.premium_until,
         u.email::text, p.is_banned, p.ban_reason,
         p.daily_limit_override,
         public.effective_daily_limit(p.id),
         (select count(*)::int from public.transfers t
           where t.sender_id = p.id and t.created_at >= v_day_start),
         (select count(*)::int from public.referrals r
           where r.referrer_id = p.id),
         public.referral_active_count(p.id),
         p.created_at, u.last_sign_in_at
  from public.profiles p
  left join auth.users u on u.id = p.id
  order by p.created_at desc
  limit 1000;
end $$;

drop function if exists public.admin_list_payments();
create function public.admin_list_payments()
returns table (
  id uuid, user_id uuid, display_name text, phone text,
  method text, trxid text, amount int, status text,
  created_at timestamptz, reviewed_at timestamptz, reviewed_by uuid,
  email text
)
language plpgsql stable security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  return query
  select pr.id, pr.user_id, p.display_name, p.phone,
         pr.method, pr.trxid, pr.amount, pr.status,
         pr.created_at, pr.reviewed_at, pr.reviewed_by,
         u.email::text
  from public.payment_requests pr
  join public.profiles p on p.id = pr.user_id
  left join auth.users u on u.id = pr.user_id
  order by (pr.status = 'pending') desc, pr.created_at desc
  limit 1000;
end $$;

-- ------------------------------------------------------------- grants
revoke all on function
  public.referral_daily_cap(),
  public.file_expiry_days(),
  public.admin_set_referral_cap(int),
  public.admin_set_file_expiry_days(int),
  public.referral_active_count(uuid),
  public.my_referral_stats(),
  public.search_profile_by_phone(text),
  public.create_transfer(text, text, text, bigint, uuid[], bigint),
  public.cleanup_expired_transfers(),
  public.approve_payment(uuid),
  public.admin_set_premium(uuid, int),
  public.admin_storage_usage(),
  public.admin_list_users(),
  public.admin_list_payments()
  from public, anon;
grant execute on function
  public.referral_daily_cap(),
  public.file_expiry_days(),
  public.admin_set_referral_cap(int),
  public.admin_set_file_expiry_days(int),
  public.referral_active_count(uuid),
  public.my_referral_stats(),
  public.search_profile_by_phone(text),
  public.create_transfer(text, text, text, bigint, uuid[], bigint),
  public.cleanup_expired_transfers(),
  public.approve_payment(uuid),
  public.admin_set_premium(uuid, int),
  public.admin_storage_usage(),
  public.admin_list_users(),
  public.admin_list_payments()
  to authenticated;
