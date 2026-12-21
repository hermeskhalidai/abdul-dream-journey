-- Migration 20: message anyone (Messenger-like, Abdul 2026-12-21).
-- Root cause: Discover opens chat with any joined person, but
-- can_message required an accepted contact, and the chat list only
-- showed accepted contacts — so a message from one profile never
-- appeared for the other profile. Also live insert policies were
-- inconsistent (a banned test account could still insert).
-- Fix: can_message = existing profile, neither banned, not blocked
-- (accepted contact NOT required). Drop every insert policy on
-- messages and recreate exactly one. conversation_partners() lists
-- everyone I have messages with, contact or not.
create or replace function public.can_message(other uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select other is not null and auth.uid() is not null and other <> auth.uid()
    and exists (select 1 from public.profiles where id=other)
    and not public.is_banned(auth.uid()) and not public.is_banned(other)
    and not exists (select 1 from public.contacts where status='blocked'
      and ((requester_id=auth.uid() and addressee_id=other)
        or (addressee_id=auth.uid() and requester_id=other)))
$$;
do $$ declare p record; begin
  for p in select policyname from pg_policies
    where schemaname='public' and tablename='messages' and cmd='INSERT'
  loop execute format('drop policy %I on public.messages', p.policyname); end loop;
end $$;
create policy "messages_insert_sender" on public.messages
  for insert to authenticated
  with check (sender_id = auth.uid() and public.can_message(recipient_id));
create or replace function public.conversation_partners()
returns table(id uuid, display_name text, avatar_url text, last_body text,
  last_at timestamptz, last_mine boolean, unread_count int)
language sql stable security definer set search_path=public as $$
  with mine as (
    select case when sender_id=auth.uid() then recipient_id else sender_id end as other_id,
      body, created_at, sender_id, read_at, deleted_at
    from public.messages where sender_id=auth.uid() or recipient_id=auth.uid()),
  ranked as (select *, row_number() over (partition by other_id order by created_at desc) rn from mine)
  select p.id, p.display_name, p.avatar_url,
    case when r.deleted_at is not null then '' else r.body end,
    r.created_at, r.sender_id=auth.uid(),
    (select count(*)::int from mine m where m.other_id=p.id
       and m.sender_id=p.id and m.read_at is null and m.deleted_at is null)
  from ranked r join public.profiles p on p.id=r.other_id where r.rn=1
  order by r.created_at desc
$$;
revoke all on function public.conversation_partners() from public, anon;
grant execute on function public.conversation_partners() to authenticated;
grant execute on function public.can_message(uuid) to authenticated;
-- Unban the Muse test account left banned by admin testing.
update public.profiles set is_banned=false, banned_at=null, ban_reason=null
  where id='528ee439-c206-4564-93e4-5252585dd294';
notify pgrst, 'reload schema';
