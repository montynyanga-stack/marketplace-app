-- Run after referral_v2.sql. Lets users see their own referral and payout history.
-- No names, phone numbers or account details of anyone are returned.
create or replace function referral_history() returns json
language sql security definer set search_path = public as $$
  select coalesce(json_agg(x order by x.created_at desc), '[]') from (
    select 'referral' as kind, status, 1 as amount, created_at
      from referrals where referrer = auth.uid()
    union all
    select 'payout', status, amount, created_at
      from referral_payouts where user_id = auth.uid()
  ) x
$$;
revoke execute on function referral_history() from public, anon;
grant execute on function referral_history() to authenticated;
