-- Inbox fix (Abdul 2026-12-22): received photo/video must stay viewable
-- and downloadable on web even after save; sender visible; sent visible.
-- Root causes: mark_saved deleted server file once all saved (web then
-- blank/no download), can_send_to only accepted contacts (chat/discover
-- person photo failed), fetchInbox hid deleted_at rows.
begin;
-- Any joined person may receive photo/video (mirrors message-anyone),
-- unless banned/blocked.
create or replace function public.can_send_to(other uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select other is not null and other <> auth.uid()
    and exists(select 1 from public.profiles where id=other)
    and not public.is_banned(auth.uid()) and not public.is_banned(other)
    and not exists(select 1 from public.contacts where status='blocked'
      and ((requester_id=auth.uid() and addressee_id=other)
        or (addressee_id=auth.uid() and requester_id=other)))
$$;
-- Save no longer deletes server copy; expiry cleanup (14d setting) does.
create or replace function public.mark_saved(p_recipient_row_id uuid)
returns text language plpgsql security definer set search_path=public as $$
begin
  update public.transfer_recipients
     set status='saved', delivered_at=coalesce(delivered_at,now()),
         saved_at=coalesce(saved_at,now())
   where id=p_recipient_row_id and recipient_id=auth.uid();
  if not found then raise exception 'recipient_row_not_found'; end if;
  return null;
end $$;
-- Recipient keeps read while file exists (even if old deleted_at stamp).
create or replace function public.can_read_photo_object(object_name text)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.transfers t where t.storage_path=object_name
    and (t.sender_id=auth.uid()
      or (t.status='ready' and not public.is_banned(auth.uid())
          and exists(select 1 from public.transfer_recipients r
                     where r.transfer_id=t.id and r.recipient_id=auth.uid()))))
$$;
-- Sender/recipient names always readable by transfer party (re-assert).
drop policy if exists "profiles_select_own_or_contact" on public.profiles;
create policy "profiles_select_own_or_contact" on public.profiles
  for select to authenticated
  using (id=auth.uid() or public.is_contact_party(id)
         or public.shares_group_with(id) or public.is_transfer_party(id));
revoke all on function public.can_send_to(uuid), public.can_read_photo_object(text), public.mark_saved(uuid) from public, anon;
grant execute on function public.can_send_to(uuid), public.can_read_photo_object(text), public.mark_saved(uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
