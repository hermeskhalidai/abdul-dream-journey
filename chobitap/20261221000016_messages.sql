-- ChobiTap 1-to-1 text messaging (2026-12-21). Run after migrations 1-15.
-- Safe to re-run in the SQL editor.
--
-- Security model:
--   * public.messages holds one row per text message between two users.
--   * RLS: only the two parties (sender / recipient) can read a row.
--     There is deliberately NO admin exception — the admin cannot read
--     other people's messages through the Data API.
--   * Insert: only as yourself, only to an ACCEPTED contact, and only
--     when neither side is blocked or banned (public.can_message).
--     Unlike photo sending (can_send_to, migration 10), sharing a group
--     is NOT enough to message someone — an accepted contact is required.
--   * No client UPDATE or DELETE policy at all: a message cannot be
--     edited or deleted from the app, and read_at can only be stamped
--     by the recipient through mark_messages_read() (SECURITY DEFINER),
--     so a sender can never fake a "seen" receipt.
--   * created_at / read_at are forced server-side on insert (trigger),
--     so a client cannot back-date a message or insert it pre-read.
--   * History stays readable by both parties even if they later block
--     each other; blocking only stops NEW messages (can_message).
--   * Realtime: table is added to the supabase_realtime publication
--     (RLS scopes which rows each subscriber receives), replica
--     identity full so UPDATE (read receipt) payloads carry the row.
--   * Deleting a user deletes their messages both ways (FK cascade).
--
-- Presence (same migration):
--   * profiles.last_active_at + heartbeat() RPC (call ~every 60s while
--     the app is foregrounded). Online = last_active_at within 2
--     minutes (is_online(), also computed client-side in messages.ts).
--     Profiles RLS already scopes reads to self / accepted contacts,
--     so presence is only visible to accepted contacts. A clamp
--     trigger stops a client stamping a future time to look online
--     forever (direct profile updates are own-row only, but the
--     timestamp itself is not trusted).
--   * Typing indicators use a PRIVATE Realtime broadcast channel
--     'typing:<uuidA>:<uuidB>' (uuids sorted). RLS policies on
--     realtime.messages allow join/send/receive only when the caller
--     is one of the pair AND can_message(the other) — so blocked /
--     non-contact / banned users cannot join or spoof typing. No
--     typing rows are stored anywhere.

-- ------------------------------------------------------------------ table
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles (id) on delete cascade,
  recipient_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 4000),
  created_at timestamptz not null default now(),
  read_at timestamptz,
  check (sender_id <> recipient_id),
  check (read_at is null or read_at >= created_at)
);

-- Re-run safety if the table already exists from a partial earlier run.
do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'messages_body_sane'
       and conrelid = 'public.messages'::regclass
  ) then
    alter table public.messages
      add constraint messages_body_sane
      check (char_length(btrim(body)) between 1 and 4000) not valid;
  end if;
  if not exists (
    select 1 from pg_constraint
     where conname = 'messages_not_self'
       and conrelid = 'public.messages'::regclass
  ) then
    alter table public.messages
      add constraint messages_not_self
      check (sender_id <> recipient_id) not valid;
  end if;
end $$;

-- Conversation history both directions, newest first (the lib pages
-- backwards from the latest message).
create index if not exists messages_sender_recipient_created_idx
  on public.messages (sender_id, recipient_id, created_at desc, id desc);
create index if not exists messages_recipient_sender_created_idx
  on public.messages (recipient_id, sender_id, created_at desc, id desc);
-- Unread badge / per-sender unread counts: only unread rows indexed.
create index if not exists messages_unread_idx
  on public.messages (recipient_id, sender_id, created_at desc)
  where read_at is null;

-- ------------------------------------------------------------- can_message
-- May auth.uid() send a NEW message to `other` right now?
-- Accepted contact required; a blocked row in either direction wins
-- over an accepted row (duplicate reverse-direction contact rows are
-- possible in principle: contacts is unique only per direction);
-- neither side may be banned. Mirrors can_send_to (migration 10)
-- minus the shared-group path.
create or replace function public.can_message(other uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select other is not null
     and auth.uid() is not null
     and other <> auth.uid()
     and not public.is_banned(auth.uid())
     and not public.is_banned(other)
     and not exists (
       select 1 from public.contacts
       where status = 'blocked'
         and ((requester_id = auth.uid() and addressee_id = other)
           or (addressee_id = auth.uid() and requester_id = other)))
     and public.is_accepted_contact(other)
$$;

-- ------------------------------------------------------- insert hardening
-- Force server time and an unread start, whatever the client sent.
create or replace function public.messages_before_insert()
returns trigger
language plpgsql
as $$
begin
  new.created_at := now();
  new.read_at := null;
  new.body := btrim(new.body);
  return new;
end $$;

drop trigger if exists messages_before_insert on public.messages;
create trigger messages_before_insert
  before insert on public.messages
  for each row execute function public.messages_before_insert();

-- ---------------------------------------------------------------- policies
alter table public.messages enable row level security;

-- Read: the two parties only. No admin exception.
drop policy if exists "messages_select_party" on public.messages;
create policy "messages_select_party" on public.messages
  for select to authenticated
  using (sender_id = auth.uid() or recipient_id = auth.uid());

-- Insert: as yourself, to someone you may message (accepted contact,
-- not blocked, neither side banned).
drop policy if exists "messages_insert_sender" on public.messages;
create policy "messages_insert_sender" on public.messages
  for insert to authenticated
  with check (sender_id = auth.uid() and public.can_message(recipient_id));

-- No UPDATE / DELETE policies: messages are immutable from the client.
-- read_at changes only via mark_messages_read() below.

-- ------------------------------------------------------------------ grants
-- Project was created with auto-grant off (migration 3), so explicit
-- grants are required; RLS still controls which rows are reachable.
revoke all on public.messages from public, anon, authenticated;
grant select, insert on public.messages to authenticated;

-- -------------------------------------------------------------- unread RPC
-- Total unread messages for the caller (tab badge).
create or replace function public.unread_message_count()
returns int
language plpgsql stable security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  return (
    select count(*)::int
      from public.messages
     where recipient_id = auth.uid()
       and read_at is null
  );
end $$;

-- Unread count per sender (chat list badges). Senders with zero
-- unread are omitted.
create or replace function public.unread_message_counts()
returns table (sender_id uuid, unread_count int)
language plpgsql stable security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  return query
  select m.sender_id, count(*)::int
    from public.messages m
   where m.recipient_id = auth.uid()
     and m.read_at is null
   group by m.sender_id;
end $$;

-- ------------------------------------------------------------ mark read RPC
-- Stamp read_at = now() on every unread message from p_sender_id to
-- the caller. Returns how many were marked. Only the recipient can
-- mark, only their own incoming messages; already-read rows keep
-- their original read_at. A banned account cannot use it (consistent
-- with create_transfer / can_send_to cutting banned users off).
create or replace function public.mark_messages_read(p_sender_id uuid)
returns int
language plpgsql security definer set search_path = public
as $$
declare
  v_count int;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if p_sender_id is null or p_sender_id = auth.uid() then
    raise exception 'invalid_sender';
  end if;
  if public.is_banned(auth.uid()) then
    raise exception 'account_banned';
  end if;
  update public.messages
     set read_at = now()
   where recipient_id = auth.uid()
     and sender_id = p_sender_id
     and read_at is null;
  get diagnostics v_count = row_count;
  return v_count;
end $$;

revoke all on function
  public.can_message(uuid),
  public.unread_message_count(),
  public.unread_message_counts(),
  public.mark_messages_read(uuid)
  from public, anon;
grant execute on function
  public.can_message(uuid),
  public.unread_message_count(),
  public.unread_message_counts(),
  public.mark_messages_read(uuid)
  to authenticated;

-- -------------------------------------------------------------- realtime
alter table public.messages replica identity full;

do $$
begin
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime'
                   and schemaname = 'public' and tablename = 'messages') then
    alter publication supabase_realtime add table public.messages;
  end if;
end $$;

-- ---------------------------------------------------------------- presence
alter table public.profiles
  add column if not exists last_active_at timestamptz;

create index if not exists profiles_last_active_idx
  on public.profiles (last_active_at desc nulls last);

-- Never trust a client-supplied presence timestamp from the future.
create or replace function public.clamp_last_active_at()
returns trigger
language plpgsql
as $$
begin
  if new.last_active_at is not null
     and new.last_active_at > now() + interval '1 minute' then
    new.last_active_at := now();
  end if;
  return new;
end $$;

drop trigger if exists profiles_clamp_last_active on public.profiles;
create trigger profiles_clamp_last_active
  before insert or update of last_active_at on public.profiles
  for each row execute function public.clamp_last_active_at();

-- Stamp my own last_active_at = now(). Returns the stamped time.
-- (Also bumps profiles.updated_at via the migration 1 touch trigger.)
create or replace function public.heartbeat()
returns timestamptz
language plpgsql security definer set search_path = public
as $$
declare
  v_at timestamptz;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if public.is_banned(auth.uid()) then
    raise exception 'account_banned';
  end if;
  update public.profiles
     set last_active_at = now()
   where id = auth.uid()
  returning last_active_at into v_at;
  if v_at is null then
    raise exception 'profile_not_found';
  end if;
  return v_at;
end $$;

-- Online = active within the last 2 minutes. Only answerable for
-- myself or an accepted contact (presence is not public).
create or replace function public.is_online(p_user uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select coalesce((
    select p.last_active_at > now() - interval '2 minutes'
      from public.profiles p
     where p.id = p_user
       and (p_user = auth.uid() or public.is_accepted_contact(p_user))
  ), false)
$$;

revoke all on function public.heartbeat(), public.is_online(uuid)
  from public, anon;
grant execute on function public.heartbeat(), public.is_online(uuid)
  to authenticated;

-- ------------------------------------------------------ typing (broadcast)
-- Topic shape: typing:<uuid>:<uuid> with the two user ids sorted, so
-- both sides compute the same topic (messages.ts typingTopic()).
-- The caller may join only as one of the pair, and only while they
-- may message the other person (accepted contact, not blocked,
-- neither banned) — same gate as sending a message.
create or replace function public.can_join_typing_topic(p_topic text)
returns boolean
language plpgsql stable security definer set search_path = public
as $$
declare
  v_a text;
  v_b text;
  v_other uuid;
begin
  if auth.uid() is null or p_topic is null then
    return false;
  end if;
  if p_topic !~ '^typing:[0-9a-fA-F-]{36}:[0-9a-fA-F-]{36}$' then
    return false;
  end if;
  v_a := split_part(p_topic, ':', 2);
  v_b := split_part(p_topic, ':', 3);
  if v_a = v_b then
    return false;
  end if;
  if auth.uid()::text = v_a then
    v_other := v_b::uuid;
  elsif auth.uid()::text = v_b then
    v_other := v_a::uuid;
  else
    return false;
  end if;
  return public.can_message(v_other);
exception when others then
  return false;
end $$;

revoke all on function public.can_join_typing_topic(text) from public, anon;
grant execute on function public.can_join_typing_topic(text) to authenticated;

-- Private-channel authorization: SELECT = receive, INSERT = send,
-- broadcast extension only (no presence extension on this topic).
-- Guarded so the migration still runs where the realtime schema is
-- absent (e.g. a plain local Postgres); on Supabase it always exists.
-- Note: do NOT enable RLS on realtime.messages here — it is already
-- enabled and the table is not owned by the migration role.
do $$
begin
  if exists (select 1 from pg_class c
             join pg_namespace n on n.oid = c.relnamespace
             where n.nspname = 'realtime' and c.relname = 'messages') then
    execute 'drop policy if exists "typing_broadcast_receive" on realtime.messages';
    execute $pol$
      create policy "typing_broadcast_receive" on realtime.messages
        for select to authenticated
        using (
          realtime.messages.extension = 'broadcast'
          and public.can_join_typing_topic(realtime.topic())
        )
    $pol$;
    execute 'drop policy if exists "typing_broadcast_send" on realtime.messages';
    execute $pol$
      create policy "typing_broadcast_send" on realtime.messages
        for insert to authenticated
        with check (
          realtime.messages.extension = 'broadcast'
          and public.can_join_typing_topic(realtime.topic())
        )
    $pol$;
  end if;
end $$;
