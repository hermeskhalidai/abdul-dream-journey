-- ChobiTap migration 8 (2026-12-20).
--
-- =====================================================================
-- SECTION 1: VIDEO SENDING  (this section only; referral section is
-- added separately below by whoever owns it — do not merge the two)
-- =====================================================================
--
-- What changes:
--   * transfers.duration_ms (nullable) — video length from the picker.
--   * Storage bucket 'photos' (same bucket, name kept so existing
--     objects/policies keep working): allowed_mime_types gains
--     'video/*', file_size_limit raised 50 MiB -> 500 MiB.
--   * create_transfer gains p_duration_ms (default null), accepts
--     image/* up to 50 MiB and video/* up to 500 MiB. Everything else
--     is identical to migration 7: idempotent per sender+storage_path,
--     recipient validation, and the free daily limit — a video counts
--     as exactly one transfer, same as a photo.
--   * The old 5-argument create_transfer is dropped; the new one has a
--     default for p_duration_ms, so already-installed app versions
--     calling with the original 5 named arguments keep working.
--
-- FREE-TIER WARNING (read before relying on 500 MiB):
--   Supabase free plan = 1 GB total storage and a 50 MB global max
--   upload size (Dashboard -> Storage -> Settings). Raising this
--   bucket to 500 MiB does NOT lift the global cap: uploads over
--   50 MB will still be rejected until the global limit is raised
--   (paid plan) — and even then, two 500 MiB videos fill the free
--   1 GB. The app surfaces that rejection as "file too large".
--   Files are deleted once every recipient saves (max 30 days), which
--   is what keeps this workable at all.
--
-- Safe to re-run in the SQL editor.

-- ---------------------------------------------------------- duration
alter table public.transfers
  add column if not exists duration_ms bigint;

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'transfers_duration_ms_sane'
       and conrelid = 'public.transfers'::regclass
  ) then
    alter table public.transfers
      add constraint transfers_duration_ms_sane
      check (duration_ms is null or (duration_ms >= 0 and duration_ms <= 86400000));
  end if;
end $$;

-- ------------------------------------------------------- storage bucket
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 524288000, array['image/*', 'video/*'])
on conflict (id) do update
  set public = false,
      file_size_limit = 524288000,
      allowed_mime_types = array['image/*', 'video/*'];

-- --------------------------------------------------------- transfer RPC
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

-- Remove the old 5-argument overload so 5-argument calls unambiguously
-- resolve to the new function (p_duration_ms defaults to null).
drop function if exists public.create_transfer(text, text, text, bigint, uuid[]);

revoke all on function public.create_transfer(text, text, text, bigint, uuid[], bigint)
  from public, anon;
grant execute on function public.create_transfer(text, text, text, bigint, uuid[], bigint)
  to authenticated;

-- =====================================================================
-- END OF SECTION 1: VIDEO SENDING
-- (Referral section, if any, goes below this line.)
-- =====================================================================
