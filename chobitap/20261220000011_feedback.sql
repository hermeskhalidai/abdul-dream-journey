-- ChobiTap help feedback (2026-12-20): suggestion / problem / help
-- messages from the in-app help page, with an optional 1-5 rating.
--
-- Security model (same shape as the rest of the app):
--   * A signed-in user can insert feedback only as themselves and only
--     with status 'new' (they cannot mark their own feedback read/done),
--     and can select only their own rows (so they see the status the
--     admin sets: new -> read -> done).
--   * The admin (public.is_admin(), migration 1) can select, update
--     (status) and delete every row.
--   * admin_list_feedback() is a SECURITY DEFINER RPC so the admin
--     inbox can show the sender's name/email/phone; profiles RLS does
--     not let the admin read arbitrary profiles directly. It raises
--     'admin_only' for anyone else, like the migration 10 RPCs.
--   * Deleting a user deletes their feedback (FK cascade).
--
-- Safe to re-run. Run after migrations 1-10.

-- ------------------------------------------------------------------ table
create table if not exists public.feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  category text not null check (category in ('suggestion', 'problem', 'help')),
  message text not null check (char_length(btrim(message)) between 1 and 2000),
  rating int check (rating is null or (rating >= 1 and rating <= 5)),
  -- Optional scrubbed technical info (app version, device, last errors)
  -- the user chose to attach from the problem form; see src/lib/debug.ts.
  -- It never contains photos or personal data (scrubbed client-side).
  debug_info text check (debug_info is null or char_length(debug_info) <= 8000),
  status text not null default 'new' check (status in ('new', 'read', 'done')),
  created_at timestamptz not null default now()
);

alter table public.feedback
  add column if not exists debug_info text;

-- Re-run safety if the table already exists from a partial earlier run.
do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'feedback_category_sane'
       and conrelid = 'public.feedback'::regclass
  ) then
    alter table public.feedback
      add constraint feedback_category_sane
      check (category in ('suggestion', 'problem', 'help')) not valid;
  end if;
  if not exists (
    select 1 from pg_constraint
     where conname = 'feedback_message_sane'
       and conrelid = 'public.feedback'::regclass
  ) then
    alter table public.feedback
      add constraint feedback_message_sane
      check (char_length(btrim(message)) between 1 and 2000) not valid;
  end if;
  if not exists (
    select 1 from pg_constraint
     where conname = 'feedback_rating_sane'
       and conrelid = 'public.feedback'::regclass
  ) then
    alter table public.feedback
      add constraint feedback_rating_sane
      check (rating is null or (rating >= 1 and rating <= 5)) not valid;
  end if;
  if not exists (
    select 1 from pg_constraint
     where conname = 'feedback_debug_info_sane'
       and conrelid = 'public.feedback'::regclass
  ) then
    alter table public.feedback
      add constraint feedback_debug_info_sane
      check (debug_info is null or char_length(debug_info) <= 8000) not valid;
  end if;
  if not exists (
    select 1 from pg_constraint
     where conname = 'feedback_status_sane'
       and conrelid = 'public.feedback'::regclass
  ) then
    alter table public.feedback
      add constraint feedback_status_sane
      check (status in ('new', 'read', 'done')) not valid;
  end if;
end $$;

create index if not exists feedback_user_created_idx
  on public.feedback (user_id, created_at desc);
create index if not exists feedback_status_created_idx
  on public.feedback (status, created_at desc);

alter table public.feedback enable row level security;

-- ---------------------------------------------------------------- policies
-- Insert: own row only, always starting as 'new'.
drop policy if exists "feedback_insert_own" on public.feedback;
create policy "feedback_insert_own" on public.feedback
  for insert to authenticated
  with check (user_id = auth.uid() and status = 'new');

-- Select: own rows, or everything for the admin.
drop policy if exists "feedback_select_own_or_admin" on public.feedback;
create policy "feedback_select_own_or_admin" on public.feedback
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- Update (status changes): admin only.
drop policy if exists "feedback_update_admin" on public.feedback;
create policy "feedback_update_admin" on public.feedback
  for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- Delete: admin only.
drop policy if exists "feedback_delete_admin" on public.feedback;
create policy "feedback_delete_admin" on public.feedback
  for delete to authenticated
  using (public.is_admin());

-- ------------------------------------------------------------------ grants
revoke all on public.feedback from public, anon;
grant select, insert, update, delete on public.feedback to authenticated;

-- ------------------------------------------------------------- admin inbox
-- Drop first so re-running after an earlier draft (different return
-- columns) cannot fail with "cannot change return type".
drop function if exists public.admin_list_feedback();
create function public.admin_list_feedback()
returns table (
  id uuid, user_id uuid, category text, message text, rating int,
  debug_info text, status text, created_at timestamptz,
  display_name text, email text, phone text
)
language plpgsql stable security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  return query
  select f.id, f.user_id, f.category, f.message, f.rating,
         f.debug_info, f.status, f.created_at,
         p.display_name, u.email::text, p.phone
  from public.feedback f
  join public.profiles p on p.id = f.user_id
  left join auth.users u on u.id = f.user_id
  order by (f.status = 'new') desc, f.created_at desc
  limit 500;
end $$;

revoke all on function public.admin_list_feedback() from public, anon;
grant execute on function public.admin_list_feedback() to authenticated;
