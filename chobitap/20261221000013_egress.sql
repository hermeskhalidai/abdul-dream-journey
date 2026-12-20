-- ChobiTap admin egress meter (2026-12-21). Run after migrations 1-12.
-- Safe to re-run in the SQL editor.
--
-- admin_egress_usage(): admin-only ESTIMATE of this calendar month's
-- downloaded bytes, against the Supabase free-plan 5 GB egress limit
-- (5 GiB = 5368709120 bytes, same binary convention as the 1 GiB
-- storage meter in migration 12; display reference only, nothing is
-- enforced here).
--
-- How the estimate is built (schema facts, migration 5):
--   * transfer_recipients.status is 'sent' | 'delivered' | 'saved',
--     with delivered_at / saved_at timestamps. mark_delivered stamps
--     delivered_at once; mark_saved stamps saved_at and backfills
--     delivered_at if it was still null. There is no updated_at /
--     created_at on transfer_recipients, so delivered_at/saved_at are
--     the only usable event times.
--   * A recipient row counts ONCE toward this month when it is
--     delivered/saved and delivered_at OR saved_at falls inside the
--     current calendar month (Asia/Dhaka, like the rest of the app's
--     day/month boundaries). Its contribution is the transfer's full
--     size_bytes. So: delivered last month + saved this month counts
--     this month (the save download happened now); delivered and
--     saved in the same month still counts only once.
--
-- Why it is only an estimate (real egress will differ):
--   * Under-counts: repeat downloads / re-saves of the same file,
--     preview streaming before/without a delivered mark, the sender
--     viewing their own file, avatars and all API/auth traffic.
--   * Over-counts: a file marked delivered in the inbox but never
--     fully downloaded counts at full size, and a delivered-then-
--     saved file may have been downloaded only once while the month
--     split above can attribute it to the later month.
--   * The provider's billing period may not start on the 1st; this
--     meter always shows the Dhaka calendar month (period_start /
--     period_end are returned so the UI can label it honestly).
-- Treat it as an early-warning gauge (yellow >70%, red >90% in the
-- admin UI), not a bill. The provider dashboard stays the truth.

create or replace function public.admin_egress_usage()
returns table (
  period_start timestamptz,
  period_end timestamptz,
  estimated_bytes bigint,
  limit_bytes bigint,
  percent_used numeric,
  download_count bigint,
  delivered_count bigint,
  saved_count bigint
)
language plpgsql stable security definer set search_path = public
as $$
declare
  v_start timestamptz :=
    date_trunc('month', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka';
  v_end timestamptz :=
    (date_trunc('month', now() at time zone 'Asia/Dhaka') + interval '1 month')
      at time zone 'Asia/Dhaka';
  v_limit constant bigint := 5368709120;  -- 5 GiB free-plan egress
begin
  if not public.is_admin() then
    raise exception 'admin_only';
  end if;
  return query
  select v_start,
         v_end,
         coalesce(sum(t.size_bytes), 0)::bigint,
         v_limit,
         round(coalesce(sum(t.size_bytes), 0)::numeric * 100 / v_limit, 2),
         count(*)::bigint,
         count(*) filter (where r.status = 'delivered')::bigint,
         count(*) filter (where r.status = 'saved')::bigint
    from public.transfer_recipients r
    join public.transfers t on t.id = r.transfer_id
   where r.status in ('delivered', 'saved')
     and ((r.delivered_at >= v_start and r.delivered_at < v_end)
       or (r.saved_at >= v_start and r.saved_at < v_end));
end $$;

-- ------------------------------------------------------------- grants
revoke all on function public.admin_egress_usage() from public, anon;
grant execute on function public.admin_egress_usage() to authenticated;
