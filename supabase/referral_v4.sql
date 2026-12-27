-- Run after referral_v3.sql.
-- 1. New referrals earn nothing until an admin approves them.
alter table public.referrals alter column status set default 'flagged';
create or replace function public.hold_referral() returns trigger
language plpgsql as $$
begin
  new.status := 'flagged';
  return new;
end $$;
drop trigger if exists hold_referral on public.referrals;
create trigger hold_referral before insert on public.referrals
  for each row execute function public.hold_referral();

create or replace function admin_referrals() returns json
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from app_admins where user_id = auth.uid()) then raise exception 'not allowed'; end if;
  return (select coalesce(json_agg(x), '[]') from (
    select 'account' as kind, user_id::text as id, method || ': ' || account as title, 'Approve payout details' as note
      from referral_accounts where not approved
    union all
    select 'payout', id::text, 'K' || amount || ' to ' || method || ': ' || account, 'Send the money, then approve'
      from referral_payouts where status = 'pending'
    union all
    select 'referral', referred::text, '+260' || phone, 'New referral: check it before approving'
      from referrals where status = 'flagged'
  ) x);
end $$;

-- 2. NRC photos and selfies must never be public.
update storage.buckets set public = false where id = 'verification';

-- 3. Check the result: "public" must be false, and review who can read the files.
select id, public from storage.buckets where id = 'verification';
select policyname, cmd, roles, qual, with_check from pg_policies
  where schemaname = 'storage' and tablename = 'objects';
