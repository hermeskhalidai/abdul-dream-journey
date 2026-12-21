-- Discover people: list all users (name+photo+email+phone, Abdul decision) for signed-in users.
create or replace function public.discover_people(p_search text default '', p_limit int default 50, p_offset int default 0)
returns table(id uuid, display_name text, avatar_url text, email text, phone text, relation text)
language sql stable security definer set search_path=public as $$
  select p.id, p.display_name, p.avatar_url, u.email::text, p.phone,
    case when c.id is null then 'none'
         when c.status='accepted' then 'accepted'
         when c.status='pending' and c.requester_id=auth.uid() then 'pending_out'
         when c.status='pending' then 'pending_in'
         else 'none' end
  from public.profiles p join auth.users u on u.id=p.id
  left join public.contacts c
    on (c.requester_id=auth.uid() and c.addressee_id=p.id)
    or (c.addressee_id=auth.uid() and c.requester_id=p.id)
  where auth.uid() is not null
    and p.id <> auth.uid()
    and coalesce(p.is_banned,false)=false
    and coalesce(c.status,'') <> 'blocked'
    and (coalesce(p_search,'')='' or p.display_name ilike '%'||p_search||'%')
  order by p.display_name nulls last
  limit least(greatest(p_limit,1),100) offset greatest(p_offset,0);
$$;
revoke all on function public.discover_people(text,int,int) from public, anon;
grant execute on function public.discover_people(text,int,int) to authenticated;
