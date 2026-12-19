-- ChobiTap Steps 4-8: photo transfers, free limit + premium payments,
-- groups, reports, push tokens, private storage bucket, account deletion.
--
-- Storage decision (Abdul, 2026-12-20): photos live in Supabase Storage
-- private bucket 'photos' for now (no card needed); the app talks to it
-- only through src/lib/storage.ts so Cloudflare R2 can replace it later.
--
-- Security model:
--   * All writes go through SECURITY DEFINER RPCs that check the caller;
--     tables have RLS on and only SELECT (plus sender delete of own
--     transfer, own push tokens) is granted to authenticated users.
--   * A transfer is visible to its sender always, to a recipient only
--     once status='ready' (upload finished) and not deleted.
--   * Free limit is enforced server-side in create_transfer
--     (Asia/Dhaka calendar day, app_settings.free_daily_limit, default 10).
--     Premium = public.has_premium(uid) from migration 2 (admin, or
--     is_premium with premium_until null/future). Premium price 49 taka.
--   * Storage objects: sender uploads only into own folder
--     (<uid>/<file>); read only for sender / ready-transfer recipient;
--     delete for own folder, or any party once the transfer is marked
--     deleted (all recipients saved, or expired via cleanup RPC).
--
-- This file is idempotent-ish: safe to re-run in the SQL editor.

-- ---------------------------------------------------------------- tables

create table if not exists public.transfers (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles (id) on delete cascade,
  storage_path text not null unique,
  file_name text not null,
  mime_type text not null,
  size_bytes bigint not null check (size_bytes > 0),
  status text not null default 'uploading' check (status in ('uploading', 'ready')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '30 days'),
  deleted_at timestamptz
);
create index if not exists transfers_sender_created_idx
  on public.transfers (sender_id, created_at desc);
create index if not exists transfers_expires_idx
  on public.transfers (expires_at) where deleted_at is null;

create table if not exists public.transfer_recipients (
  id uuid primary key default gen_random_uuid(),
  transfer_id uuid not null references public.transfers (id) on delete cascade,
  recipient_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'sent' check (status in ('sent', 'delivered', 'saved')),
  delivered_at timestamptz,
  saved_at timestamptz,
  unique (transfer_id, recipient_id)
);
create index if not exists transfer_recipients_recipient_idx
  on public.transfer_recipients (recipient_id, status);
create index if not exists transfer_recipients_transfer_idx
  on public.transfer_recipients (transfer_id);

create table if not exists public.payment_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  method text not null check (method in ('bkash', 'nagad', 'rocket', 'upay')),
  trxid text not null,
  amount int not null default 49 check (amount > 0),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references public.profiles (id) on delete set null
);
create index if not exists payment_requests_user_idx
  on public.payment_requests (user_id, created_at desc);
create index if not exists payment_requests_status_idx
  on public.payment_requests (status, created_at desc);
-- One live claim per transaction id: a TrxID cannot be reused by anyone
-- while pending or after approval. Rejected ones may be resubmitted.
create unique index if not exists payment_requests_trxid_live_unique
  on public.payment_requests (method, upper(trxid))
  where status in ('pending', 'approved');

create table if not exists public.groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 80),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  invite_code text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.group_members (
  group_id uuid not null references public.groups (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  primary key (group_id, user_id)
);
create index if not exists group_members_user_idx
  on public.group_members (user_id);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  reported_id uuid not null references public.profiles (id) on delete cascade,
  reason text not null check (char_length(btrim(reason)) between 1 and 500),
  created_at timestamptz not null default now(),
  check (reporter_id <> reported_id)
);

create table if not exists public.push_tokens (
  user_id uuid not null references public.profiles (id) on delete cascade,
  token text not null check (char_length(token) between 10 and 512),
  platform text not null default 'unknown',
  updated_at timestamptz not null default now(),
  primary key (user_id, token)
);

alter table public.transfers enable row level security;
alter table public.transfer_recipients enable row level security;
alter table public.payment_requests enable row level security;
alter table public.groups enable row level security;
alter table public.group_members enable row level security;
alter table public.reports enable row level security;
alter table public.push_tokens enable row level security;

-- ------------------------------------------------- premium-field guard
-- profiles UPDATE policy (migration 1) lets a user update their own row;
-- without this guard anyone could set is_admin/is_premium on themselves.
-- Only an admin (or a direct SQL/service context with no auth.uid(), e.g.
-- the dashboard) may change premium/admin fields. Admin RPCs below run
-- as the admin caller, so they pass. App profile edits (name/avatar/
-- phone) are unaffected.
create or replace function public.guard_profile_privilege_fields()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if (new.is_admin is distinct from old.is_admin
      or new.is_premium is distinct from old.is_premium
      or new.premium_until is distinct from old.premium_until)
     and auth.uid() is not null
     and not public.is_admin() then
    raise exception 'premium/admin fields can only be changed by an admin';
  end if;
  return new;
end $$;

drop trigger if exists profiles_guard_privilege on public.profiles;
create trigger profiles_guard_privilege
  before update on public.profiles
  for each row execute function public.guard_profile_privilege_fields();

-- ------------------------------------------------------------- helpers
-- SECURITY DEFINER helpers used inside RLS policies. They run as the
-- function owner, so policy checks never recurse into other policies.

create or replace function public.free_daily_limit()
returns int
language sql stable security definer set search_path = public
as $$
  select coalesce(
    (select case when value ~ '^[0-9]+$' then value::int end
       from public.app_settings where key = 'free_daily_limit'),
    10)
$$;

create or replace function public.is_transfer_sender(p_transfer_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.transfers
                 where id = p_transfer_id and sender_id = auth.uid())
$$;

create or replace function public.is_transfer_recipient(p_transfer_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.transfer_recipients
                 where transfer_id = p_transfer_id and recipient_id = auth.uid())
$$;

create or replace function public.is_group_member(p_group_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.group_members
                 where group_id = p_group_id and user_id = auth.uid())
$$;

-- True when caller and other share at least one group.
create or replace function public.shares_group_with(other uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1
    from public.group_members mine
    join public.group_members theirs on theirs.group_id = mine.group_id
    where mine.user_id = auth.uid() and theirs.user_id = other
  )
$$;

-- True when caller and other are sender/recipient of some transfer.
-- Lets inbox/sent screens show the other person's name/photo even when
-- they are group-only contacts (no contact row).
create or replace function public.is_transfer_party(other uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.transfers t
    join public.transfer_recipients r on r.transfer_id = t.id
    where (t.sender_id = auth.uid() and r.recipient_id = other)
       or (t.sender_id = other and r.recipient_id = auth.uid())
  )
$$;

-- Caller may send to other: accepted contact, or shared group, and not
-- blocked in either direction.
create or replace function public.can_send_to(other uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select other is not null
     and other <> auth.uid()
     and not exists (
       select 1 from public.contacts
       where status = 'blocked'
         and ((requester_id = auth.uid() and addressee_id = other)
           or (addressee_id = auth.uid() and requester_id = other)))
     and (public.is_accepted_contact(other) or public.shares_group_with(other))
$$;

-- Storage object read: sender of the transfer at this path, or a
-- recipient while the transfer is ready and not deleted.
create or replace function public.can_read_photo_object(object_name text)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.transfers t
    where t.storage_path = object_name
      and (t.sender_id = auth.uid()
           or (t.status = 'ready' and t.deleted_at is null
               and exists (select 1 from public.transfer_recipients r
                           where r.transfer_id = t.id
                             and r.recipient_id = auth.uid())))
  )
$$;

-- Storage object delete: own folder (cleanup own uploads/unsend), or any
-- party once the transfer is marked deleted (all saved / expired).
create or replace function public.can_delete_photo_object(object_name text)
returns boolean
language sql stable security definer set search_path = public
as $$
  select (storage.foldername(object_name))[1] = auth.uid()::text
      or exists (
    select 1 from public.transfers t
    where t.storage_path = object_name
      and t.deleted_at is not null
      and (t.sender_id = auth.uid()
           or exists (select 1 from public.transfer_recipients r
                      where r.transfer_id = t.id
                        and r.recipient_id = auth.uid()))
  )
$$;

-- ---------------------------------------------------------- RLS policies
-- Writes are RPC-only except where noted; no INSERT/UPDATE policy means
-- direct writes are denied even if a grant existed.

drop policy if exists "transfers_select_party" on public.transfers;
create policy "transfers_select_party" on public.transfers
  for select to authenticated
  using (sender_id = auth.uid()
         or (status = 'ready' and public.is_transfer_recipient(id)));

-- Sender may delete own transfer row (cancel a failed/unsent upload).
drop policy if exists "transfers_delete_sender" on public.transfers;
create policy "transfers_delete_sender" on public.transfers
  for delete to authenticated
  using (sender_id = auth.uid());

drop policy if exists "transfer_recipients_select_party" on public.transfer_recipients;
create policy "transfer_recipients_select_party" on public.transfer_recipients
  for select to authenticated
  using (recipient_id = auth.uid() or public.is_transfer_sender(transfer_id));

drop policy if exists "payment_requests_select_own_or_admin" on public.payment_requests;
create policy "payment_requests_select_own_or_admin" on public.payment_requests
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

drop policy if exists "groups_select_member" on public.groups;
create policy "groups_select_member" on public.groups
  for select to authenticated
  using (public.is_group_member(id));

drop policy if exists "group_members_select_member" on public.group_members;
create policy "group_members_select_member" on public.group_members
  for select to authenticated
  using (public.is_group_member(group_id));

drop policy if exists "reports_insert_own" on public.reports;
create policy "reports_insert_own" on public.reports
  for insert to authenticated
  with check (reporter_id = auth.uid());

drop policy if exists "reports_select_admin" on public.reports;
create policy "reports_select_admin" on public.reports
  for select to authenticated
  using (public.is_admin());

drop policy if exists "push_tokens_own" on public.push_tokens;
create policy "push_tokens_own" on public.push_tokens
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Profile read extension: group-sharers and transfer parties also need
-- name/photo (inbox/sent/group screens). Still no browsing: only people
-- already connected to the caller in one of these ways.
drop policy if exists "profiles_select_own_or_contact" on public.profiles;
create policy "profiles_select_own_or_contact" on public.profiles
  for select to authenticated
  using (id = auth.uid()
         or public.is_contact_party(id)
         or public.shares_group_with(id)
         or public.is_transfer_party(id));

-- ---------------------------------------------------------------- grants
revoke all on public.transfers, public.transfer_recipients,
  public.payment_requests, public.groups, public.group_members,
  public.reports, public.push_tokens from public, anon;

grant select, delete on public.transfers to authenticated;
grant select on public.transfer_recipients to authenticated;
grant select on public.payment_requests to authenticated;
grant select on public.groups to authenticated;
grant select on public.group_members to authenticated;
grant select, insert on public.reports to authenticated;
grant select, insert, update, delete on public.push_tokens to authenticated;

-- Helper functions are evaluated inside policies as the querying user,
-- so authenticated needs EXECUTE on them.
revoke all on function public.free_daily_limit(),
  public.is_transfer_sender(uuid), public.is_transfer_recipient(uuid),
  public.is_group_member(uuid), public.shares_group_with(uuid),
  public.is_transfer_party(uuid), public.can_send_to(uuid),
  public.can_read_photo_object(text), public.can_delete_photo_object(text),
  public.guard_profile_privilege_fields()
  from public, anon;
grant execute on function public.free_daily_limit(),
  public.is_transfer_sender(uuid), public.is_transfer_recipient(uuid),
  public.is_group_member(uuid), public.shares_group_with(uuid),
  public.is_transfer_party(uuid), public.can_send_to(uuid),
  public.can_read_photo_object(text), public.can_delete_photo_object(text)
  to authenticated;

-- ------------------------------------------------------- storage bucket
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 52428800, array['image/*'])
on conflict (id) do update
  set public = false,
      file_size_limit = 52428800,
      allowed_mime_types = array['image/*'];

drop policy if exists "photos_insert_own_folder" on storage.objects;
create policy "photos_insert_own_folder" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'photos'
              and (storage.foldername(name))[1] = auth.uid()::text);

-- Upsert retry of the same path performs an UPDATE; own folder only.
drop policy if exists "photos_update_own_folder" on storage.objects;
create policy "photos_update_own_folder" on storage.objects
  for update to authenticated
  using (bucket_id = 'photos'
         and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'photos'
              and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "photos_select_party" on storage.objects;
create policy "photos_select_party" on storage.objects
  for select to authenticated
  using (bucket_id = 'photos' and public.can_read_photo_object(name));

drop policy if exists "photos_delete_party" on storage.objects;
create policy "photos_delete_party" on storage.objects
  for delete to authenticated
  using (bucket_id = 'photos' and public.can_delete_photo_object(name));

-- -------------------------------------------------------------- realtime
alter table public.transfers replica identity full;
alter table public.transfer_recipients replica identity full;

do $$
begin
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime'
                   and schemaname = 'public' and tablename = 'transfers') then
    alter publication supabase_realtime add table public.transfers;
  end if;
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime'
                   and schemaname = 'public' and tablename = 'transfer_recipients') then
    alter publication supabase_realtime add table public.transfer_recipients;
  end if;
end $$;

-- --------------------------------------------------------- transfer RPCs

-- Create a transfer (status 'uploading') + recipient rows. The app then
-- uploads the file to storage_path and calls mark_transfer_ready.
-- Raises 'free_limit_reached' when a free user is at today's limit
-- (Asia/Dhaka day). One transfer = one photo, however many recipients.
create or replace function public.create_transfer(
  p_storage_path text,
  p_file_name text,
  p_mime_type text,
  p_size_bytes bigint,
  p_recipient_ids uuid[]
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
begin
  if v_uid is null then
    raise exception 'not_authenticated';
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
  if p_mime_type is null or p_mime_type not like 'image/%' then
    raise exception 'invalid_mime_type';
  end if;
  if p_size_bytes is null or p_size_bytes <= 0 or p_size_bytes > 52428800 then
    raise exception 'invalid_size';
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
    (sender_id, storage_path, file_name, mime_type, size_bytes, status)
  values
    (v_uid, p_storage_path, p_file_name, p_mime_type, p_size_bytes, 'uploading')
  returning id into v_transfer_id;

  insert into public.transfer_recipients (transfer_id, recipient_id, status)
  select v_transfer_id, r, 'sent' from unnest(v_recipients) as r;

  return v_transfer_id;
end $$;

create or replace function public.mark_transfer_ready(p_transfer_id uuid)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  update public.transfers
     set status = 'ready'
   where id = p_transfer_id and sender_id = auth.uid();
  if not found then
    raise exception 'transfer_not_found';
  end if;
end $$;

create or replace function public.mark_delivered(p_recipient_row_id uuid)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  update public.transfer_recipients
     set status = 'delivered',
         delivered_at = coalesce(delivered_at, now())
   where id = p_recipient_row_id
     and recipient_id = auth.uid()
     and status = 'sent';
  if not found then
    -- Already delivered/saved is fine (idempotent); not mine is not.
    if not exists (select 1 from public.transfer_recipients
                   where id = p_recipient_row_id
                     and recipient_id = auth.uid()) then
      raise exception 'recipient_row_not_found';
    end if;
  end if;
end $$;

-- Mark saved to gallery. When every recipient has saved, the transfer is
-- marked deleted and its storage_path is returned so the app deletes the
-- file (server copy lives only until everyone has it, max 30 days).
create or replace function public.mark_saved(p_recipient_row_id uuid)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  v_transfer_id uuid;
  v_path text;
begin
  update public.transfer_recipients
     set status = 'saved',
         delivered_at = coalesce(delivered_at, now()),
         saved_at = coalesce(saved_at, now())
   where id = p_recipient_row_id and recipient_id = auth.uid()
  returning transfer_id into v_transfer_id;
  if v_transfer_id is null then
    raise exception 'recipient_row_not_found';
  end if;

  if not exists (select 1 from public.transfer_recipients
                 where transfer_id = v_transfer_id and status <> 'saved') then
    update public.transfers
       set deleted_at = now()
     where id = v_transfer_id and deleted_at is null
    returning storage_path into v_path;
    return v_path;  -- null if another recipient already triggered delete
  end if;
  return null;
end $$;

create or replace function public.my_usage_today()
returns table (used int, daily_limit int, premium boolean)
language plpgsql stable security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  return query
  select (select count(*)::int from public.transfers
          where sender_id = auth.uid()
            and created_at >= (date_trunc('day', now() at time zone 'Asia/Dhaka')
                                 at time zone 'Asia/Dhaka')),
         public.free_daily_limit(),
         public.has_premium(auth.uid());
end $$;

-- Mark expired (30 days) and stale never-finished uploads deleted;
-- returns storage paths for the caller to remove from the bucket.
-- Any signed-in user may call it (app does so on start); it only ever
-- touches transfers past their expiry.
create or replace function public.cleanup_expired_transfers()
returns setof text
language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  return query
  update public.transfers
     set deleted_at = now()
   where deleted_at is null
     and (expires_at < now()
          or (status = 'uploading' and created_at < now() - interval '1 day'))
  returning storage_path;
end $$;

-- ---------------------------------------------------------- payment RPCs
-- Premium is 49 taka/month, paid manually (bKash/Nagad/Rocket/Upay to
-- Abdul's number), then approved by admin here. No payment gateway.

create or replace function public.submit_payment(p_method text, p_trxid text)
returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  v_trxid text := upper(btrim(coalesce(p_trxid, '')));
  v_id uuid;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if p_method is null or p_method not in ('bkash', 'nagad', 'rocket', 'upay') then
    raise exception 'invalid_method';
  end if;
  if char_length(v_trxid) < 4 or char_length(v_trxid) > 64 then
    raise exception 'invalid_trxid';
  end if;
  if exists (select 1 from public.payment_requests
             where method = p_method and upper(trxid) = v_trxid
               and status in ('pending', 'approved')) then
    raise exception 'trxid_already_used';
  end if;
  insert into public.payment_requests (user_id, method, trxid, amount, status)
  values (auth.uid(), p_method, v_trxid, 49, 'pending')
  returning id into v_id;
  return v_id;
end $$;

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
         premium_until = greatest(coalesce(premium_until, now()), now())
                         + interval '30 days'
   where id = v_user_id;
end $$;

create or replace function public.reject_payment(p_id uuid)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  update public.payment_requests
     set status = 'rejected', reviewed_at = now(), reviewed_by = auth.uid()
   where id = p_id and status = 'pending';
  if not found then
    raise exception 'payment_not_pending';
  end if;
end $$;

-- profiles has no email column (email lives in auth.users, not exposed);
-- admin identifies payers by display name + phone.
create or replace function public.admin_list_payments()
returns table (
  id uuid, user_id uuid, display_name text, phone text,
  method text, trxid text, amount int, status text,
  created_at timestamptz, reviewed_at timestamptz, reviewed_by uuid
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
         pr.created_at, pr.reviewed_at, pr.reviewed_by
  from public.payment_requests pr
  join public.profiles p on p.id = pr.user_id
  order by (pr.status = 'pending') desc, pr.created_at desc
  limit 200;
end $$;

create or replace function public.admin_list_users()
returns table (
  id uuid, display_name text, avatar_url text, phone text,
  is_admin boolean, is_premium boolean, premium_until timestamptz
)
language plpgsql stable security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  return query
  select p.id, p.display_name, p.avatar_url, p.phone,
         p.is_admin, p.is_premium, p.premium_until
  from public.profiles p
  order by p.created_at desc
  limit 500;
end $$;

-- p_days > 0: grant/extend premium by that many days from the later of
-- now / current expiry. p_days = 0: revoke. Admin cannot revoke self
-- (owner stays premium; is_admin is never touched here).
create or replace function public.admin_set_premium(p_user_id uuid, p_days int)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  if p_days is null or p_days < 0 or p_days > 3650 then
    raise exception 'invalid_days';
  end if;
  if p_days = 0 and p_user_id = auth.uid() then
    raise exception 'cannot_revoke_self';
  end if;
  if p_days > 0 then
    update public.profiles
       set is_premium = true,
           premium_until = greatest(coalesce(premium_until, now()), now())
                           + make_interval(days => p_days)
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

create or replace function public.admin_set_free_limit(p_limit int)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  if p_limit is null or p_limit < 0 or p_limit > 10000 then
    raise exception 'invalid_limit';
  end if;
  insert into public.app_settings (key, value, updated_at)
  values ('free_daily_limit', p_limit::text, now())
  on conflict (key) do update
    set value = excluded.value, updated_at = now();
end $$;

-- ------------------------------------------------------------ group RPCs

create or replace function public.create_group(p_name text)
returns table (id uuid, name text, invite_code text)
language plpgsql security definer set search_path = public
as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_code text;
  v_group_id uuid;
  v_attempt int := 0;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if char_length(v_name) < 1 or char_length(v_name) > 80 then
    raise exception 'invalid_group_name';
  end if;
  loop
    v_attempt := v_attempt + 1;
    -- 10-char uppercase hex code; no pgcrypto needed.
    v_code := upper(substr(md5(gen_random_uuid()::text), 1, 10));
    begin
      insert into public.groups as g (name, owner_id, invite_code)
      values (v_name, auth.uid(), v_code)
      returning g.id into v_group_id;
      exit;
    exception when unique_violation then
      if v_attempt >= 5 then raise; end if;
    end;
  end loop;
  insert into public.group_members (group_id, user_id, role)
  values (v_group_id, auth.uid(), 'owner');
  return query select v_group_id, v_name, v_code;
end $$;

-- Join by invite code (case-insensitive). Idempotent for members.
create or replace function public.join_group(p_code text)
returns table (id uuid, name text)
language plpgsql security definer set search_path = public
as $$
declare
  v_group_id uuid;
  v_name text;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  select g.id, g.name into v_group_id, v_name
  from public.groups g
  where g.invite_code = upper(btrim(coalesce(p_code, '')));
  if v_group_id is null then
    raise exception 'group_not_found';
  end if;
  insert into public.group_members (group_id, user_id, role)
  values (v_group_id, auth.uid(), 'member')
  on conflict (group_id, user_id) do nothing;
  return query select v_group_id, v_name;
end $$;

-- Member leaves; owner leaving deletes the whole group (members cascade).
create or replace function public.leave_group(p_group_id uuid)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_owner uuid;
begin
  select g.owner_id into v_owner from public.groups g where g.id = p_group_id;
  if v_owner is null then
    raise exception 'group_not_found';
  end if;
  if v_owner = auth.uid() then
    delete from public.groups where groups.id = p_group_id;
  else
    delete from public.group_members
     where group_id = p_group_id and user_id = auth.uid();
    if not found then
      raise exception 'not_member';
    end if;
  end if;
end $$;

create or replace function public.my_groups()
returns table (id uuid, name text, invite_code text, owner_id uuid, member_count int)
language plpgsql stable security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  return query
  select g.id, g.name, g.invite_code, g.owner_id,
         (select count(*)::int from public.group_members gm
          where gm.group_id = g.id)
  from public.groups g
  join public.group_members mine
    on mine.group_id = g.id and mine.user_id = auth.uid()
  order by g.created_at desc;
end $$;

create or replace function public.group_member_list(p_group_id uuid)
returns table (user_id uuid, display_name text, avatar_url text, role text)
language plpgsql stable security definer set search_path = public
as $$
begin
  if not public.is_group_member(p_group_id) then
    raise exception 'not_member';
  end if;
  return query
  select gm.user_id, p.display_name, p.avatar_url, gm.role
  from public.group_members gm
  join public.profiles p on p.id = gm.user_id
  where gm.group_id = p_group_id
  order by (gm.role = 'owner') desc, gm.joined_at asc;
end $$;

-- ------------------------------------------------- report / push / delete

create or replace function public.report_user(p_reported_id uuid, p_reason text)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if p_reported_id is null or p_reported_id = auth.uid() then
    raise exception 'invalid_reported_user';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 1
     or char_length(btrim(p_reason)) > 500 then
    raise exception 'invalid_reason';
  end if;
  insert into public.reports (reporter_id, reported_id, reason)
  values (auth.uid(), p_reported_id, btrim(p_reason));
end $$;

create or replace function public.register_push_token(p_token text, p_platform text)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if char_length(btrim(coalesce(p_token, ''))) < 10 then
    raise exception 'invalid_push_token';
  end if;
  insert into public.push_tokens (user_id, token, platform, updated_at)
  values (auth.uid(), btrim(p_token), coalesce(nullif(btrim(p_platform), ''), 'unknown'), now())
  on conflict (user_id, token) do update
    set platform = excluded.platform, updated_at = now();
end $$;

-- Tokens only for people the caller may send to (accepted contact or
-- shared group, not blocked, never self) — push tokens are not public.
create or replace function public.push_tokens_for(p_user_ids uuid[])
returns table (user_id uuid, token text)
language plpgsql stable security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  return query
  select pt.user_id, pt.token
  from public.push_tokens pt
  where pt.user_id = any (coalesce(p_user_ids, array[]::uuid[]))
    and public.can_send_to(pt.user_id);
end $$;

-- Delete own account completely: own storage objects, then the auth user
-- (profiles/transfers/contacts/groups/payments/reports/tokens cascade).
-- Note: deleting storage.objects rows directly can orphan the underlying
-- file bytes in Supabase's object store; the app best-effort removes its
-- own files via the Storage API first when it can. Rows are removed here
-- regardless so nothing stays reachable.
create or replace function public.delete_my_account()
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  begin
    delete from storage.objects
     where bucket_id = 'photos'
       and (storage.foldername(name))[1] = v_uid::text;
  exception when others then
    null;  -- account deletion must not fail because of storage cleanup
  end;
  delete from auth.users where id = v_uid;
end $$;

-- ------------------------------------------------------------- RPC grants
revoke all on function
  public.create_transfer(text, text, text, bigint, uuid[]),
  public.mark_transfer_ready(uuid),
  public.mark_delivered(uuid),
  public.mark_saved(uuid),
  public.my_usage_today(),
  public.cleanup_expired_transfers(),
  public.submit_payment(text, text),
  public.approve_payment(uuid),
  public.reject_payment(uuid),
  public.admin_list_payments(),
  public.admin_list_users(),
  public.admin_set_premium(uuid, int),
  public.admin_set_free_limit(int),
  public.create_group(text),
  public.join_group(text),
  public.leave_group(uuid),
  public.my_groups(),
  public.group_member_list(uuid),
  public.report_user(uuid, text),
  public.register_push_token(text, text),
  public.push_tokens_for(uuid[]),
  public.delete_my_account()
  from public, anon;

grant execute on function
  public.create_transfer(text, text, text, bigint, uuid[]),
  public.mark_transfer_ready(uuid),
  public.mark_delivered(uuid),
  public.mark_saved(uuid),
  public.my_usage_today(),
  public.cleanup_expired_transfers(),
  public.submit_payment(text, text),
  public.approve_payment(uuid),
  public.reject_payment(uuid),
  public.admin_list_payments(),
  public.admin_list_users(),
  public.admin_set_premium(uuid, int),
  public.admin_set_free_limit(int),
  public.create_group(text),
  public.join_group(text),
  public.leave_group(uuid),
  public.my_groups(),
  public.group_member_list(uuid),
  public.report_user(uuid, text),
  public.register_push_token(text, text),
  public.push_tokens_for(uuid[]),
  public.delete_my_account()
  to authenticated;
