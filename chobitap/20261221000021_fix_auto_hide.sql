-- Migration 21: remove the live auto-hide trigger on messages.
--
-- Symptom: a message is hidden the moment it is sent, so it never
-- appears for the other profile. No migration in this repo creates
-- such a trigger -- it exists only on the live database (created
-- during the partial/manual application of migrations 16-18), so
-- its name is not known here. This migration therefore finds it by
-- behaviour, not by name:
--
--   * ANY trigger on public.messages (or public.message_hidden)
--     other than the two legitimate ones this repo defines
--     (messages_before_insert, messages_guard_identity) -- a
--     wrapper trigger whose body merely calls a helper that
--     inserts into message_hidden must not slip through by
--     having an innocent name and body; and
--   * any leftover function (other than the legitimate
--     delete_message_for_me RPC) whose body inserts into
--     message_hidden and which no remaining trigger uses.
--
-- The legitimate triggers are never touched: they are excluded
-- by name everywhere below. Internal (FK) triggers are excluded
-- via tgisinternal.
--
-- False hidden rows left behind by the trigger are then deleted:
-- a row whose hidden_at is exactly the message's created_at was
-- written in the same instant the message was created, i.e. by the
-- trigger, not by a user pressing "delete for me" afterwards
-- (that always happens in a later transaction, so its hidden_at
-- is strictly greater than created_at). Genuine delete-for-me rows
-- are preserved.
--
-- Idempotent: running it again finds no suspect trigger and no
-- false rows, and simply reports zero.

-- ---------------------------------------------------------- 1. inspect
-- What is about to be dropped (visible in the SQL editor result).
select c.relname as table_name,
       t.tgname as trigger_name,
       n.nspname || '.' || p.proname
         || '(' || pg_get_function_identity_arguments(p.oid) || ')'
         as trigger_function,
       pg_get_triggerdef(t.oid) as trigger_definition
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_namespace cn on cn.oid = c.relnamespace
  join pg_proc p on p.oid = t.tgfoid
  join pg_namespace n on n.oid = p.pronamespace
 where not t.tgisinternal
   and cn.nspname = 'public'
   and c.relname in ('messages', 'message_hidden')
   and t.tgname not in ('messages_before_insert',
                        'messages_guard_identity');

-- ------------------------------------------------- 2. drop trigger(s)
-- and their function(s), plus any orphan helper that inserts into
-- message_hidden (delete_message_for_me is the one legitimate
-- inserter and is preserved).
do $$
declare
  r record;
  v_trigger_funcs oid[];
begin
  if to_regclass('public.messages') is null
     or to_regclass('public.message_hidden') is null then
    raise exception 'messages/message_hidden table missing - run migrations 16-18 first';
  end if;

  -- Remember the suspect trigger functions before dropping the
  -- triggers, so the functions can be dropped afterwards even if
  -- their body only calls a helper.
  select array_agg(distinct p.oid) into v_trigger_funcs
    from pg_trigger t
    join pg_class c on c.oid = t.tgrelid
    join pg_namespace cn on cn.oid = c.relnamespace
    join pg_proc p on p.oid = t.tgfoid
   where not t.tgisinternal
     and cn.nspname = 'public'
     and c.relname in ('messages', 'message_hidden')
     and t.tgname not in ('messages_before_insert',
                          'messages_guard_identity');

  for r in
    select c.relname as table_name, t.tgname as trigger_name
      from pg_trigger t
      join pg_class c on c.oid = t.tgrelid
      join pg_namespace cn on cn.oid = c.relnamespace
      join pg_proc p on p.oid = t.tgfoid
     where not t.tgisinternal
       and cn.nspname = 'public'
       and c.relname in ('messages', 'message_hidden')
       and t.tgname not in ('messages_before_insert',
                            'messages_guard_identity')
  loop
    raise notice 'dropping auto-hide trigger % on public.%',
      r.trigger_name, r.table_name;
    execute format('drop trigger if exists %I on public.%I',
                   r.trigger_name, r.table_name);
  end loop;

  -- Drop the remembered trigger functions and any orphan function
  -- that inserts into message_hidden, provided no surviving
  -- trigger still uses it. No CASCADE: if something unexpected
  -- depends on one, fail loudly instead of silently breaking it.
  for r in
    select n.nspname as schema_name,
           p.proname as function_name,
           pg_get_function_identity_arguments(p.oid) as args
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname <> 'delete_message_for_me'
       and (p.oid = any (coalesce(v_trigger_funcs, '{}'::oid[]))
            or p.prosrc ~* 'insert[[:space:]]+into[[:space:]]+(public[[:space:]]*\.[[:space:]]*)?message_hidden([[:space:](]|$)')
       and not exists (select 1 from pg_trigger t
                        where t.tgfoid = p.oid)
  loop
    raise notice 'dropping auto-hide function %.%(%)',
      r.schema_name, r.function_name, r.args;
    execute format('drop function if exists %I.%I(%s)',
                   r.schema_name, r.function_name, r.args);
  end loop;
end $$;

-- ------------------------------------------- 3. delete false hidden
-- Rows written in the same instant as the message itself.
with deleted as (
  delete from public.message_hidden h
   using public.messages m
   where h.message_id = m.id
     and h.hidden_at = m.created_at
  returning 1
)
select count(*) as false_hidden_rows_deleted from deleted;

-- --------------------------------------------------------- 4. verify
-- Fail the whole run if anything suspect survived; otherwise show
-- the triggers that remain on messages (the legitimate ones) and
-- the remaining false-row count, which must be zero.
do $$
declare
  v_triggers int;
  v_false_rows int;
begin
  select count(*) into v_triggers
    from pg_trigger t
    join pg_class c on c.oid = t.tgrelid
    join pg_namespace cn on cn.oid = c.relnamespace
    join pg_proc p on p.oid = t.tgfoid
   where not t.tgisinternal
     and cn.nspname = 'public'
     and c.relname in ('messages', 'message_hidden')
     and t.tgname not in ('messages_before_insert',
                          'messages_guard_identity');

  select count(*) into v_false_rows
    from public.message_hidden h
    join public.messages m on m.id = h.message_id
   where h.hidden_at = m.created_at;

  if v_triggers > 0 or v_false_rows > 0 then
    raise exception 'auto-hide cleanup incomplete: % suspect trigger(s), % false hidden row(s) remain',
      v_triggers, v_false_rows;
  end if;
  raise notice 'auto-hide cleanup verified: no suspect trigger, no false hidden rows';
end $$;

select c.relname as table_name,
       t.tgname as remaining_trigger,
       p.proname as trigger_function
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_namespace cn on cn.oid = c.relnamespace
  join pg_proc p on p.oid = t.tgfoid
 where not t.tgisinternal
   and cn.nspname = 'public'
   and c.relname in ('messages', 'message_hidden')
 order by c.relname, t.tgname;

notify pgrst, 'reload schema';
