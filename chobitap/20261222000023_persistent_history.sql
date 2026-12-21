-- Persistent history (Abdul 2026-12-22): metadata rows are retained
-- forever (who sent what to whom, when); only the server FILE expires
-- (cleanup sets deleted_at + client removes object). Local device copy
-- (app document dir / gallery / web IndexedDB) remains viewable.
begin;
create or replace function public.my_transfer_history(p_limit int default 500)
returns table(direction text, transfer_id uuid, peer_id uuid, peer_name text,
  file_name text, mime_type text, size_bytes bigint, duration_ms bigint,
  created_at timestamptz, recipient_status text, file_available boolean)
language sql stable security definer set search_path=public as $$
  select 'received', t.id, t.sender_id, p.display_name, t.file_name, t.mime_type,
         t.size_bytes, t.duration_ms, t.created_at, r.status, t.deleted_at is null
    from public.transfer_recipients r
    join public.transfers t on t.id=r.transfer_id
    left join public.profiles p on p.id=t.sender_id
   where r.recipient_id=auth.uid() and t.status='ready'
  union all
  select 'sent', t.id, r.recipient_id, p.display_name, t.file_name, t.mime_type,
         t.size_bytes, t.duration_ms, t.created_at, r.status, t.deleted_at is null
    from public.transfers t
    join public.transfer_recipients r on r.transfer_id=t.id
    left join public.profiles p on p.id=r.recipient_id
   where t.sender_id=auth.uid() and t.status='ready'
  order by created_at desc limit least(greatest(p_limit,1),1000)
$$;
revoke all on function public.my_transfer_history(int) from public, anon;
grant execute on function public.my_transfer_history(int) to authenticated;
-- Cleanup must never delete metadata: re-assert file-only expiry.
create or replace function public.cleanup_expired_transfers()
returns setof text language plpgsql security definer set search_path=public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  delete from public.search_attempts where created_at < now() - interval '1 day';
  return query update public.transfers set deleted_at=now()
   where deleted_at is null
     and (expires_at < now()
          or created_at + make_interval(days => public.file_expiry_days()) < now()
          or (status='uploading' and created_at < now() - interval '1 day'))
  returning storage_path;
end $$;
revoke all on function public.cleanup_expired_transfers() from public, anon;
grant execute on function public.cleanup_expired_transfers() to authenticated;
notify pgrst, 'reload schema';
commit;
