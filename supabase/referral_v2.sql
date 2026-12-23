-- Run after referral.sql.
create table if not exists referral_accounts(
  user_id uuid primary key references auth.users on delete cascade,
  method text not null, account text not null,
  approved boolean not null default false);
alter table referral_accounts enable row level security;

create or replace function save_payout_account(p_method text, p_account text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return 'Please log in first.'; end if;
  if length(trim(coalesce(p_account,''))) < 8 then return 'Enter your mobile money or bank details.'; end if;
  insert into referral_accounts values (auth.uid(), p_method, trim(p_account), false)
  on conflict (user_id) do update set method = excluded.method, account = excluded.account, approved = false;
  return 'ok';
end $$;

create or replace function payout_account() returns json
language sql security definer set search_path = public as $$
  select row_to_json(a) from referral_accounts a where user_id = auth.uid()
$$;

drop function if exists request_payout(text, text);
create or replace function request_payout() returns text
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); bal int; a referral_accounts;
begin
  if me is null then return 'Please log in first.'; end if;
  select * into a from referral_accounts where user_id = me;
  if a.user_id is null or not a.approved then return 'Your payout details are not approved yet.'; end if;
  perform pg_advisory_xact_lock(hashtext(me::text));
  bal := (referral_summary()->>'balance')::int;
  if bal < 20 then return 'You need at least K20 to withdraw.'; end if;
  insert into referral_payouts(user_id, amount, method, account) values (me, bal, a.method, a.account);
  return 'ok';
end $$;

-- Owner only (accounts listed in app_admins).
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
    select 'referral', referred::text, '+260' || phone, 'Flagged: same network as referrer'
      from referrals where status = 'flagged'
  ) x);
end $$;

create or replace function admin_referral_act(p_kind text, p_id text, p_ok boolean) returns text
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from app_admins where user_id = auth.uid()) then raise exception 'not allowed'; end if;
  if p_kind = 'account' then
    if p_ok then update referral_accounts set approved = true where user_id = p_id::uuid;
    else delete from referral_accounts where user_id = p_id::uuid; end if;
  elsif p_kind = 'payout' then
    update referral_payouts set status = case when p_ok then 'paid' else 'rejected' end
      where id = p_id::bigint and status = 'pending';
  elsif p_kind = 'referral' then
    update referrals set status = case when p_ok then 'credited' else 'rejected' end
      where referred = p_id::uuid and status = 'flagged';
  end if;
  return 'ok';
end $$;

revoke execute on function save_payout_account(text,text), payout_account(), request_payout(), admin_referrals(), admin_referral_act(text,text,boolean) from public, anon;
grant execute on function save_payout_account(text,text), payout_account(), request_payout(), admin_referrals(), admin_referral_act(text,text,boolean) to authenticated;
