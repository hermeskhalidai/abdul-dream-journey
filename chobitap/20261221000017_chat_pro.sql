-- ChobiTap chat pro features (2026-12-21). Run after migrations 1-16.
-- Safe to re-run in the SQL editor.
--
-- Adds, on top of migration 16 (1-to-1 messages):
--   * Edit own message within 15 minutes of sending (edit_message RPC;
--     edited_at stamped server-side). After the window, or for someone
--     else's message, the RPC raises and nothing changes.
--   * Delete for everyone (delete_message_for_everyone RPC, own
--     messages only, no time limit): tombstone row stays so ordering /
--     replies keep their place, but body is cleared to '' and
--     deleted_at is stamped. Reactions on it are removed and its
--     reply quote snapshot is cleared. Idempotent.
--   * Delete for me (delete_message_for_me RPC): a row in
--     public.message_hidden hides the message for that one user only.
--     The messages SELECT policy excludes rows hidden for auth.uid(),
--     so list paging, the chat-list last message and search all skip
--     them server-side; the other party still sees the message.
--     There is deliberately no un-hide RPC (WhatsApp-style).
--   * Replies: messages.reply_to_id + reply_snapshot (jsonb quote:
--     {sender_id, body, created_at, deleted}). The snapshot is built
--     by the before-insert trigger from the real target row — any
--     client-supplied snapshot is discarded, so a quote cannot be
--     forged. The target must belong to the SAME conversation (the
--     {sender, recipient} pair, either direction) or the insert
--     raises 'invalid_reply_target'. The trigger runs as the caller,
--     so a target from another conversation is invisible under RLS
--     and fails the same way (no existence leak). Replying to a
--     tombstone is allowed; its snapshot body is empty, deleted=true.
--     Snapshot body is truncated to 500 chars.
--   * Reactions: public.message_reactions, primary key
--     (message_id, user_id) = at most ONE reaction per user per
--     message. toggle_reaction RPC: same emoji again removes it, a
--     different emoji replaces it. Emoji is allow-listed server-side
--     (must match REACTION_EMOJIS in src/lib/messages.ts). Only a
--     party to the message may react; not on a tombstone, not on a
--     message hidden for the caller, not while banned.
--   * Search: search_messages RPC — substring (ILIKE, wildcards
--     escaped) over the caller's own conversations only, optional
--     single-conversation scope. Tombstones and messages hidden for
--     the caller never match.
--
-- Security model (unchanged from 16, extended):
--   * Still NO client UPDATE/DELETE grant or policy on messages, and
--     no INSERT/UPDATE/DELETE grant on message_hidden /
--     message_reactions either: every mutation goes through a
--     SECURITY DEFINER RPC that re-checks ownership / party /
--     banned / window itself. Direct table writes from the app fail.
--   * Reads: messages = the two parties minus my hidden rows (still
--     no admin exception); reactions = parties to that message;
--     hidden rows = only my own (the other party cannot learn that I
--     deleted a message for myself).
--   * Insert hardening: created_at / read_at / edited_at /
--     deleted_at are forced server-side, so a client cannot insert a
--     pre-edited or pre-deleted message, nor a forged quote.
--   * Identity columns (sender, recipient, created_at, reply_to_id)
--     are immutable even for definer RPCs (guard trigger).
--   * Unread counts exclude tombstones and messages hidden for the
--     recipient; mark_messages_read skips tombstones.
--   * Realtime: message_reactions + message_hidden join the
--     supabase_realtime publication with replica identity full (so
--     DELETE payloads carry the old row); messages already publishes
--     UPDATEs, which now carry edits and tombstones. RLS scopes
--     delivery per subscriber.
--   * Deleting a user cascades their messages, hidden rows and
--     reactions (FK cascade). Deleting a message row (only possible
--     via user deletion / service role) sets replies' reply_to_id
--     null; their snapshot quote survives.

-- ---------------------------------------------------------------- columns
alter table public.messages
  add column if not exists edited_at timestamptz,
  add column if not exists deleted_at timestamptz,
  add column if not exists reply_to_id uuid
    references public.messages (id) on delete set null,
  add column if not exists reply_snapshot jsonb;

-- Body rule becomes: a live message has a 1..4000 char trimmed body;
-- a tombstone (deleted_at set) has body exactly ''. Replace both the
-- inline check from migration 16 (auto-named) and its named twin.
do $$
declare
  v_con text;
begin
  for v_con in
    select conname from pg_constraint
     where conrelid = 'public.messages'::regclass
       and contype = 'c'
       and conname in ('messages_body_check', 'messages_body_sane')
  loop
    execute format('alter table public.messages drop constraint %I', v_con);
  end loop;
  if not exists (
    select 1 from pg_constraint
     where conname = 'messages_body_or_tombstone'
       and conrelid = 'public.messages'::regclass
  ) then
    alter table public.messages
      add constraint messages_body_or_tombstone check (
        (deleted_at is not null and body = '')
        or (deleted_at is null
            and char_length(btrim(body)) between 1 and 4000)
      );
  end if;
  if not exists (
    select 1 from pg_constraint
     where conname = 'messages_edited_after_created'
       and conrelid = 'public.messages'::regclass
  ) then
    alter table public.messages
      add constraint messages_edited_after_created
      check (edited_at is null or edited_at >= created_at) not valid;
  end if;
  if not exists (
    select 1 from pg_constraint
     where conname = 'messages_deleted_after_created'
       and conrelid = 'public.messages'::regclass
  ) then
    alter table public.messages
      add constraint messages_deleted_after_created
      check (deleted_at is null or deleted_at >= created_at) not valid;
  end if;
  if not exists (
    select 1 from pg_constraint
     where conname = 'messages_reply_not_self'
       and conrelid = 'public.messages'::regclass
  ) then
    alter table public.messages
      add constraint messages_reply_not_self
      check (reply_to_id is null or reply_to_id <> id) not valid;
  end if;
end $$;

create index if not exists messages_reply_to_idx
  on public.messages (reply_to_id) where reply_to_id is not null;

-- Substring search help where pg_trgm is available (it is on
-- Supabase). Guarded: search still works without it, just slower.
do $$
begin
  begin
    create extension if not exists pg_trgm;
  exception when others then
    raise notice 'pg_trgm unavailable, skipping trigram index';
  end;
  if exists (select 1 from pg_extension where extname = 'pg_trgm') then
    begin
      execute 'create index if not exists messages_body_trgm_idx '
           || 'on public.messages using gin (body gin_trgm_ops)';
    exception when others then
      raise notice 'trigram index skipped: %', sqlerrm;
    end;
  end if;
end $$;

-- ------------------------------------------------------- delete-for-me table
create table if not exists public.message_hidden (
  message_id uuid not null
    references public.messages (id) on delete cascade,
  user_id uuid not null
    references public.profiles (id) on delete cascade,
  hidden_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

create index if not exists message_hidden_user_idx
  on public.message_hidden (user_id, hidden_at desc);

alter table public.message_hidden enable row level security;

-- Only my own hidden rows are visible to me (realtime sync across my
-- devices). The other party gets nothing: no leak that I hid it.
drop policy if exists "message_hidden_select_own" on public.message_hidden;
create policy "message_hidden_select_own" on public.message_hidden
  for select to authenticated
  using (user_id = auth.uid());

-- No insert/update/delete policy: delete_message_for_me() only.
revoke all on public.message_hidden from public, anon, authenticated;
grant select on public.message_hidden to authenticated;

-- ------------------------------------------------------------ reactions table
create table if not exists public.message_reactions (
  message_id uuid not null
    references public.messages (id) on delete cascade,
  user_id uuid not null
    references public.profiles (id) on delete cascade,
  emoji text not null check (emoji in
    ('❤️', '😂', '😮', '😢', '😡', '👍', '👎', '🙏', '🔥', '🎉')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

create index if not exists message_reactions_message_idx
  on public.message_reactions (message_id, created_at);

alter table public.message_reactions enable row level security;

-- Readable by the two parties to the message. The messages subquery
-- is itself under messages RLS, so a message hidden for me also
-- hides its reactions from me.
drop policy if exists "message_reactions_select_party"
  on public.message_reactions;
create policy "message_reactions_select_party"
  on public.message_reactions
  for select to authenticated
  using (exists (
    select 1 from public.messages m
     where m.id = message_reactions.message_id
       and (m.sender_id = auth.uid() or m.recipient_id = auth.uid())
  ));

-- No insert/update/delete policy: toggle_reaction() only.
revoke all on public.message_reactions from public, anon, authenticated;
grant select on public.message_reactions to authenticated;

-- ------------------------------------------------- messages read policy (v2)
-- Same as migration 16 plus: rows I deleted for myself are excluded.
-- The hidden subquery runs under message_hidden RLS (own rows only),
-- which is exactly the set that must be excluded for auth.uid().
drop policy if exists "messages_select_party" on public.messages;
create policy "messages_select_party" on public.messages
  for select to authenticated
  using (
    (sender_id = auth.uid() or recipient_id = auth.uid())
    and not exists (
      select 1 from public.message_hidden h
       where h.message_id = messages.id
         and h.user_id = auth.uid()
    )
  );

-- ------------------------------------------------------- insert hardening v2
-- Force server time / unread / unedited / not-deleted, trim the body,
-- and validate + snapshot the reply quote. Runs as the caller
-- (security invoker), so the target lookup is under messages RLS:
-- a target in another conversation, or hidden for the sender, is
-- invisible and raises the same 'invalid_reply_target' as a
-- nonexistent id.
create or replace function public.messages_before_insert()
returns trigger
language plpgsql
as $$
declare
  v_target public.messages%rowtype;
begin
  new.created_at := now();
  new.read_at := null;
  new.edited_at := null;
  new.deleted_at := null;
  new.body := btrim(new.body);
  if new.reply_to_id is null then
    new.reply_snapshot := null;
  else
    select * into v_target
      from public.messages
     where id = new.reply_to_id;
    if not found
       or not (
         (v_target.sender_id = new.sender_id
          and v_target.recipient_id = new.recipient_id)
         or (v_target.sender_id = new.recipient_id
             and v_target.recipient_id = new.sender_id)
       ) then
      raise exception 'invalid_reply_target';
    end if;
    new.reply_snapshot := jsonb_build_object(
      'sender_id', v_target.sender_id,
      'body', case when v_target.deleted_at is not null then ''
                   else left(v_target.body, 500) end,
      'created_at', v_target.created_at,
      'deleted', v_target.deleted_at is not null
    );
  end if;
  return new;
end $$;

drop trigger if exists messages_before_insert on public.messages;
create trigger messages_before_insert
  before insert on public.messages
  for each row execute function public.messages_before_insert();

-- Identity columns never change after insert, whoever asks. The one
-- exception: reply_to_id -> null, which is the FK's ON DELETE SET
-- NULL when the quoted message's row is removed (user deletion);
-- blocking that would break the cascade.
create or replace function public.messages_guard_identity()
returns trigger
language plpgsql
as $$
begin
  if new.sender_id is distinct from old.sender_id
     or new.recipient_id is distinct from old.recipient_id
     or new.created_at is distinct from old.created_at
     or (new.reply_to_id is distinct from old.reply_to_id
         and new.reply_to_id is not null) then
    raise exception 'message_identity_immutable';
  end if;
  return new;
end $$;

drop trigger if exists messages_guard_identity on public.messages;
create trigger messages_guard_identity
  before update on public.messages
  for each row execute function public.messages_guard_identity();

-- ---------------------------------------------------------------- edit RPC
-- Edit my own live message within 15 minutes of sending.
-- Errors: not_authenticated / account_banned / message_not_found
-- (also for someone else's message: no existence leak) /
-- message_deleted / edit_window_expired / message_empty /
-- message_too_long. Returns the updated row.
create or replace function public.edit_message(
  p_message_id uuid,
  p_body text
)
returns public.messages
language plpgsql security definer set search_path = public
as $$
declare
  v_row public.messages%rowtype;
  v_body text := btrim(coalesce(p_body, ''));
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if public.is_banned(auth.uid()) then
    raise exception 'account_banned';
  end if;
  if char_length(v_body) = 0 then
    raise exception 'message_empty';
  end if;
  if char_length(v_body) > 4000 then
    raise exception 'message_too_long';
  end if;
  select * into v_row from public.messages
   where id = p_message_id and sender_id = auth.uid()
   for update;
  if not found then
    raise exception 'message_not_found';
  end if;
  if v_row.deleted_at is not null then
    raise exception 'message_deleted';
  end if;
  if v_row.created_at < now() - interval '15 minutes' then
    raise exception 'edit_window_expired';
  end if;
  update public.messages
     set body = v_body, edited_at = now()
   where id = p_message_id
  returning * into v_row;
  return v_row;
end $$;

-- ------------------------------------------------- delete-for-everyone RPC
-- Tombstone my own message: body cleared, deleted_at stamped,
-- reactions removed, reply quote snapshot cleared. No time limit.
-- Idempotent: deleting an already-deleted own message returns the
-- tombstone unchanged. Returns the row.
create or replace function public.delete_message_for_everyone(
  p_message_id uuid
)
returns public.messages
language plpgsql security definer set search_path = public
as $$
declare
  v_row public.messages%rowtype;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if public.is_banned(auth.uid()) then
    raise exception 'account_banned';
  end if;
  select * into v_row from public.messages
   where id = p_message_id and sender_id = auth.uid()
   for update;
  if not found then
    raise exception 'message_not_found';
  end if;
  if v_row.deleted_at is not null then
    return v_row;
  end if;
  delete from public.message_reactions where message_id = p_message_id;
  update public.messages
     set body = '', deleted_at = now(), reply_snapshot = null
   where id = p_message_id
  returning * into v_row;
  return v_row;
end $$;

-- ------------------------------------------------------- delete-for-me RPC
-- Hide a message for me only. Either party may hide any message in
-- the conversation (mine or theirs). Idempotent. Returns true.
create or replace function public.delete_message_for_me(
  p_message_id uuid
)
returns boolean
language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if public.is_banned(auth.uid()) then
    raise exception 'account_banned';
  end if;
  if not exists (
    select 1 from public.messages
     where id = p_message_id
       and (sender_id = auth.uid() or recipient_id = auth.uid())
  ) then
    raise exception 'message_not_found';
  end if;
  insert into public.message_hidden (message_id, user_id)
  values (p_message_id, auth.uid())
  on conflict (message_id, user_id) do nothing;
  return true;
end $$;

-- ------------------------------------------------------------ reaction RPC
-- Toggle my one reaction on a message: same emoji removes it
-- (returns null), a different emoji replaces it, none yet adds it.
-- Returns my resulting emoji, or null when removed.
create or replace function public.toggle_reaction(
  p_message_id uuid,
  p_emoji text
)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  v_existing text;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if public.is_banned(auth.uid()) then
    raise exception 'account_banned';
  end if;
  if p_emoji is null or p_emoji not in
     ('❤️', '😂', '😮', '😢', '😡', '👍', '👎', '🙏', '🔥', '🎉') then
    raise exception 'invalid_emoji';
  end if;
  if not exists (
    select 1 from public.messages m
     where m.id = p_message_id
       and (m.sender_id = auth.uid() or m.recipient_id = auth.uid())
       and m.deleted_at is null
       and not exists (
         select 1 from public.message_hidden h
          where h.message_id = m.id and h.user_id = auth.uid()
       )
  ) then
    raise exception 'message_not_found';
  end if;
  select emoji into v_existing
    from public.message_reactions
   where message_id = p_message_id and user_id = auth.uid()
   for update;
  if found and v_existing = p_emoji then
    delete from public.message_reactions
     where message_id = p_message_id and user_id = auth.uid();
    return null;
  end if;
  insert into public.message_reactions (message_id, user_id, emoji)
  values (p_message_id, auth.uid(), p_emoji)
  on conflict (message_id, user_id)
  do update set emoji = excluded.emoji, updated_at = now();
  return p_emoji;
end $$;

-- -------------------------------------------------------------- search RPC
-- Substring search over my conversations (newest first). p_other_id
-- optionally scopes to one conversation. Tombstones and messages
-- hidden for me never match; ILIKE wildcards in the query are
-- escaped so '%' / '_' search literally.
create or replace function public.search_messages(
  p_query text,
  p_other_id uuid default null,
  p_limit int default 50
)
returns setof public.messages
language plpgsql stable security definer set search_path = public
as $$
declare
  v_query text := btrim(coalesce(p_query, ''));
  v_pattern text;
  v_limit int := least(greatest(coalesce(p_limit, 50), 1), 100);
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if char_length(v_query) = 0 then
    raise exception 'search_query_empty';
  end if;
  if char_length(v_query) > 100 then
    raise exception 'search_query_too_long';
  end if;
  if p_other_id is not null and p_other_id = auth.uid() then
    raise exception 'invalid_other_id';
  end if;
  v_pattern := '%' || replace(replace(replace(v_query,
    '\', '\\'), '%', '\%'), '_', '\_') || '%';
  return query
  select m.*
    from public.messages m
   where (m.sender_id = auth.uid() or m.recipient_id = auth.uid())
     and m.deleted_at is null
     and m.body ilike v_pattern escape '\'
     and (p_other_id is null
          or m.sender_id = p_other_id
          or m.recipient_id = p_other_id)
     and not exists (
       select 1 from public.message_hidden h
        where h.message_id = m.id and h.user_id = auth.uid()
     )
   order by m.created_at desc, m.id desc
   limit v_limit;
end $$;

-- ------------------------------------------- unread / mark-read (v2)
-- Same as migration 16, except tombstones and messages hidden for
-- the recipient no longer count as unread, and mark-read skips
-- tombstones (their read_at stays null; they are not unread either).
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
      from public.messages m
     where m.recipient_id = auth.uid()
       and m.read_at is null
       and m.deleted_at is null
       and not exists (
         select 1 from public.message_hidden h
          where h.message_id = m.id and h.user_id = auth.uid()
       )
  );
end $$;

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
     and m.deleted_at is null
     and not exists (
       select 1 from public.message_hidden h
        where h.message_id = m.id and h.user_id = auth.uid()
     )
   group by m.sender_id;
end $$;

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
     and read_at is null
     and deleted_at is null;
  get diagnostics v_count = row_count;
  return v_count;
end $$;

revoke all on function
  public.edit_message(uuid, text),
  public.delete_message_for_everyone(uuid),
  public.delete_message_for_me(uuid),
  public.toggle_reaction(uuid, text),
  public.search_messages(text, uuid, int),
  public.unread_message_count(),
  public.unread_message_counts(),
  public.mark_messages_read(uuid)
  from public, anon;
grant execute on function
  public.edit_message(uuid, text),
  public.delete_message_for_everyone(uuid),
  public.delete_message_for_me(uuid),
  public.toggle_reaction(uuid, text),
  public.search_messages(text, uuid, int),
  public.unread_message_count(),
  public.unread_message_counts(),
  public.mark_messages_read(uuid)
  to authenticated;

-- ---------------------------------------------------------------- realtime
alter table public.message_hidden replica identity full;
alter table public.message_reactions replica identity full;
-- messages: replica identity full + publication already set in 16;
-- re-asserted here so this file is self-contained on a fresh chain.
alter table public.messages replica identity full;

do $$
declare
  v_table text;
begin
  foreach v_table in array array['messages', 'message_hidden',
                                 'message_reactions']
  loop
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime'
                     and schemaname = 'public'
                     and tablename = v_table) then
      execute format(
        'alter publication supabase_realtime add table public.%I',
        v_table);
    end if;
  end loop;
end $$;
