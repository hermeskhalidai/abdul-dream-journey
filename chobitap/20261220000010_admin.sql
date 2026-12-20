-- ChobiTap admin panel (2026-12-20, Abdul's request).
--
-- Owner-only user management, all server-enforced (admin RPCs raise
-- 'admin_only' for anyone else; the app hiding the page is not the guard):
--   * profiles.is_banned / banned_at / ban_reason — a banned user cannot
--     send (create_transfer raises 'account_banned'), cannot receive
--     (can_send_to false both ways, inbox/storage read cut), and the app
--     shows a banned screen. Login itself is not blocked by Supabase
--     auth, so the ban is enforced at every data path instead.
--   * profiles.daily_limit_override — per-user daily limit set by admin.
--     NULL = global base (app_settings, 10) + referral bonus, as before.
--     A number (0..10000) replaces that total for this user only.
--     Enforced through effective_daily_limit(), which create_transfer
--     and my_usage_today already use — no client trust.
--   * reports.status ('open'/'dismissed'/'actioned') + review fields.
--   * Admin RPCs: stats dashboard, user list v2 (search, email, usage,
--     referrals, joined), ban/unban, per-user limit, admin delete user
--     (cascade), report list, dismiss, ban-from-report.
--   * Safety: admin cannot ban/delete themselves or another admin.
--   * Guard trigger extended: users cannot set their own ban/limit fields.
--
-- Safe to re-run. Run after migrations 1-9.

-- ---------------------------------------------------------------- columns
alter table public.profiles
  add column if not exists is_banned boolean not null default false;
alter table public.profiles
  add column if not exists banned_at timestamptz;
alter table public.profiles
  add column if not exists ban_reason text;
alter table public.profiles
  add column if not exists daily_limit_override int;

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'profiles_daily_limit_override_sane'
       and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_daily_limit_override_sane
      check (daily_limit_override is null
             or (daily_limit_override >= 0 and daily_limit_override <= 10000));
  end if;
end $$;

alter table public.reports
  add column if not exists status text not null default 'open';
alter table public.reports
  add column if not exists reviewed_at timestamptz;
alter table public.reports
  add column if not exists reviewed_by uuid references public.profiles (id) on delete set null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'reports_status_sane'
       and conrelid = 'public.reports'::regclass
  ) then
    alter table public.reports
      add constraint reports_status_sane
      check (status in ('open', 'dismissed', 'actioned'));
  end if;
end $$;

create index if not exists reports_status_created_idx
  on public.reports (status, created_at desc);
create index if not exists profiles_banned_idx
  on public.profiles (is_banned) where is_banned;

-- ------------------------------------------------- privilege-field guard
-- Extend migration 5's guard: ban + per-user limit are admin-only fields.
create or replace function public.guard_profile_privilege_fields()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if (new.is_admin is distinct from old.is_admin
      or new.is_premium is distinct from old.is_premium
      or new.premium_until is distinct from old.premium_until
      or new.is_banned is distinct from old.is_banned
      or new.banned_at is distinct from old.banned_at
      or new.ban_reason is distinct from old.ban_reason
      or new.daily_limit_override is distinct from old.daily_limit_override)
     and auth.uid() is not null
     and not public.is_admin() then
    raise exception 'premium/admin fields can only be changed by an admin';
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------- helpers
create or replace function public.is_banned(p_user uuid)
returns boolean
language sql stable security definer set search_path = public
as $$ select coalesce((select is_banned from public.profiles where id = p_user), false) $$;

-- Per-user override replaces base+referral total; NULL keeps migration 9.
create or replace function public.effective_daily_limit(p_user uuid)
returns int
language sql stable security definer set search_path = public
as $$
  select coalesce(
    (select daily_limit_override from public.profiles where id = p_user),
    public.base_free_daily_limit()
      + coalesce(public.referral_bonus_per_day(p_user), 0))
$$;

-- Sending requires both sides unbanned (also cuts push-token lookup,
-- which goes through can_send_to).
create or replace function public.can_send_to(other uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select other is not null
     and other <> auth.uid()
     and not public.is_banned(auth.uid())
     and not public.is_banned(other)
     and not exists (
       select 1 from public.contacts
       where status = 'blocked'
         and ((requester_id = auth.uid() and addressee_id = other)
           or (addressee_id = auth.uid() and requester_id = other)))
     and (public.is_accepted_contact(other) or public.shares_group_with(other))
$$;

-- Banned recipient cannot read incoming files (sender keeps own read so
-- cleanup/unsend still works). Same all-saved exception as migration 5.
create or replace function public.can_read_photo_object(object_name text)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.transfers t
    where t.storage_path = object_name
      and (t.sender_id = auth.uid()
           or (t.status = 'ready'
               and not public.is_banned(auth.uid())
               and exists (select 1 from public.transfer_recipients r
                           where r.transfer_id = t.id
                             and r.recipient_id = auth.uid())
               and (t.deleted_at is null
                    or not exists (select 1 from public.transfer_recipients r2
                                   where r2.transfer_id = t.id
                                     and r2.status <> 'saved'))))
  )
$$;

-- Inbox rows hidden from a banned recipient; sender still sees own sends.
drop policy if exists "transfers_select_party" on public.transfers;
create policy "transfers_select_party" on public.transfers
  for select to authenticated
  using (sender_id = auth.uid()
         or (status = 'ready' and public.is_transfer_recipient(id)
             and not public.is_banned(auth.uid())));

-- --------------------------------------------------------- transfer RPC
-- Migration 8 body + banned-sender check. Limit already flows through
-- free_daily_limit() -> effective_daily_limit(), so the per-user
-- override is enforced here with no other change.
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

  -- Idempotent retry: same sender + same path = same transfer.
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
  -- base + referral bonus).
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
    (sender_id, storage_path, file_name, mime_type, size_bytes, duration_ms, status)
  values
    (v_uid, p_storage_path, p_file_name, p_mime_type, p_size_bytes,
     case when v_is_video then p_duration_ms else null end, 'uploading')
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

-- ------------------------------------------------------------ admin RPCs
create or replace function public.admin_stats()
returns table (
  total_users int, banned_users int, premium_users int,
  transfers_today int, transfers_total int,
  pending_payments int, open_reports int, new_users_today int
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
  select
    (select count(*)::int from public.profiles),
    (select count(*)::int from public.profiles where is_banned),
    (select count(*)::int from public.profiles p where public.has_premium(p.id)),
    (select count(*)::int from public.transfers where created_at >= v_day_start),
    (select count(*)::int from public.transfers),
    (select count(*)::int from public.payment_requests where status = 'pending'),
    (select count(*)::int from public.reports where status = 'open'),
    (select count(*)::int from public.profiles where created_at >= v_day_start);
end $$;

-- User management list. p_search matches name / email / phone
-- (case-insensitive substring); null/empty = everyone, newest first.
create or replace function public.admin_list_users_v2(p_search text default null)
returns table (
  id uuid, email text, display_name text, avatar_url text, phone text,
  is_admin boolean, is_premium boolean, premium_until timestamptz,
  is_banned boolean, ban_reason text, daily_limit_override int,
  effective_limit int, used_today int, referral_count int,
  joined_at timestamptz, last_sign_in_at timestamptz
)
language plpgsql stable security definer set search_path = public
as $$
declare
  v_q text := nullif(btrim(coalesce(p_search, '')), '');
  v_day_start timestamptz :=
    date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka';
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  return query
  select p.id, u.email::text, p.display_name, p.avatar_url, p.phone,
         p.is_admin, p.is_premium, p.premium_until,
         p.is_banned, p.ban_reason, p.daily_limit_override,
         public.effective_daily_limit(p.id),
         (select count(*)::int from public.transfers t
           where t.sender_id = p.id and t.created_at >= v_day_start),
         (select count(*)::int from public.referrals r
           where r.referrer_id = p.id),
         p.created_at, u.last_sign_in_at
  from public.profiles p
  left join auth.users u on u.id = p.id
  where v_q is null
     or p.display_name ilike '%' || v_q || '%'
     or u.email ilike '%' || v_q || '%'
     or p.phone ilike '%' || v_q || '%'
  order by p.created_at desc
  limit 500;
end $$;

create or replace function public.admin_set_banned(
  p_user_id uuid, p_banned boolean, p_reason text default null
)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_target_admin boolean;
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  if p_user_id is null or p_banned is null then
    raise exception 'invalid_request';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'cannot_ban_self';
  end if;
  select is_admin into v_target_admin from public.profiles where id = p_user_id;
  if v_target_admin is null then
    raise exception 'user_not_found';
  end if;
  if v_target_admin then
    raise exception 'cannot_ban_admin';
  end if;
  if p_banned then
    update public.profiles
       set is_banned = true, banned_at = now(),
           ban_reason = nullif(btrim(coalesce(p_reason, '')), '')
     where id = p_user_id;
    -- Cut their push tokens so no notifications reach a banned account.
    delete from public.push_tokens where user_id = p_user_id;
  else
    update public.profiles
       set is_banned = false, banned_at = null, ban_reason = null
     where id = p_user_id;
  end if;
end $$;

-- p_limit null = back to global base + referral bonus.
create or replace function public.admin_set_user_limit(p_user_id uuid, p_limit int)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  if p_limit is not null and (p_limit < 0 or p_limit > 10000) then
    raise exception 'invalid_limit';
  end if;
  update public.profiles
     set daily_limit_override = p_limit
   where id = p_user_id;
  if not found then
    raise exception 'user_not_found';
  end if;
end $$;

-- Admin deletes a user completely: their storage objects, then the auth
-- user (profiles/transfers/contacts/groups/payments/reports/referrals/
-- tokens cascade). Same storage note as delete_my_account.
create or replace function public.admin_delete_user(p_user_id uuid)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_target_admin boolean;
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  if p_user_id is null then
    raise exception 'invalid_request';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'cannot_delete_self';
  end if;
  select is_admin into v_target_admin from public.profiles where id = p_user_id;
  if v_target_admin is null then
    raise exception 'user_not_found';
  end if;
  if v_target_admin then
    raise exception 'cannot_delete_admin';
  end if;
  begin
    delete from storage.objects
     where bucket_id = 'photos'
       and (storage.foldername(name))[1] = p_user_id::text;
  exception when others then
    null;  -- deletion must not fail because of storage cleanup
  end;
  delete from auth.users where id = p_user_id;
end $$;

create or replace function public.admin_list_reports()
returns table (
  id uuid, reason text, status text, created_at timestamptz,
  reporter_id uuid, reporter_name text,
  reported_id uuid, reported_name text, reported_email text,
  reported_is_banned boolean, reported_is_admin boolean
)
language plpgsql stable security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  return query
  select r.id, r.reason, r.status, r.created_at,
         r.reporter_id, rp.display_name,
         r.reported_id, dp.display_name, du.email::text,
         dp.is_banned, dp.is_admin
  from public.reports r
  join public.profiles rp on rp.id = r.reporter_id
  join public.profiles dp on dp.id = r.reported_id
  left join auth.users du on du.id = r.reported_id
  order by (r.status = 'open') desc, r.created_at desc
  limit 200;
end $$;

create or replace function public.admin_dismiss_report(p_id uuid)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  update public.reports
     set status = 'dismissed', reviewed_at = now(), reviewed_by = auth.uid()
   where id = p_id and status = 'open';
  if not found then
    raise exception 'report_not_open';
  end if;
end $$;

-- Ban the reported user and close the report as actioned, atomically.
create or replace function public.admin_ban_from_report(p_id uuid)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_reported uuid;
  v_reason text;
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  select reported_id, reason into v_reported, v_reason
    from public.reports where id = p_id and status = 'open';
  if v_reported is null then
    raise exception 'report_not_open';
  end if;
  perform public.admin_set_banned(v_reported, true, v_reason);
  update public.reports
     set status = 'actioned', reviewed_at = now(), reviewed_by = auth.uid()
   where id = p_id;
end $$;

-- ---------------------------------------------------------------- grants
revoke all on function
  public.is_banned(uuid),
  public.admin_stats(),
  public.admin_list_users_v2(text),
  public.admin_set_banned(uuid, boolean, text),
  public.admin_set_user_limit(uuid, int),
  public.admin_delete_user(uuid),
  public.admin_list_reports(),
  public.admin_dismiss_report(uuid),
  public.admin_ban_from_report(uuid)
  from public, anon;
grant execute on function
  public.is_banned(uuid),
  public.admin_stats(),
  public.admin_list_users_v2(text),
  public.admin_set_banned(uuid, boolean, text),
  public.admin_set_user_limit(uuid, int),
  public.admin_delete_user(uuid),
  public.admin_list_reports(),
  public.admin_dismiss_report(uuid),
  public.admin_ban_from_report(uuid)
  to authenticated;
