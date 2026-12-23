-- Refer and earn. Run once in Supabase > SQL Editor.
create table if not exists referral_codes(
  user_id uuid primary key references auth.users on delete cascade,
  code text unique not null);
create table if not exists referral_devices(
  device_hash text primary key,
  first_user uuid not null,
  ip text, created_at timestamptz default now());
create table if not exists referrals(
  referred uuid primary key,
  referrer uuid not null,
  phone text unique not null,
  device_hash text unique not null,
  ip text,
  status text not null default 'credited' check (status in ('credited','flagged','rejected')),
  created_at timestamptz default now());
create table if not exists referral_payouts(
  id bigint generated always as identity primary key,
  user_id uuid not null,
  amount int not null check (amount >= 20),
  method text not null, account text not null,
  status text not null default 'pending' check (status in ('pending','paid','rejected')),
  created_at timestamptz default now());

-- No direct access from the app; everything goes through the functions below.
alter table referral_codes enable row level security;
alter table referral_devices enable row level security;
alter table referrals enable row level security;
alter table referral_payouts enable row level security;

create or replace function request_ip() returns text language sql stable as $$
  select trim(split_part(coalesce(nullif(current_setting('request.headers', true), '')::json->>'x-forwarded-for', ''), ',', 1))
$$;

create or replace function record_device(p_device text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or length(coalesce(p_device,'')) < 8 then return; end if;
  insert into referral_devices(device_hash, first_user, ip)
  values (md5(p_device), auth.uid(), request_ip()) on conflict do nothing;
end $$;

create or replace function claim_referral(p_code text, p_phone text, p_device text)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); ref uuid; ph text; st text := 'credited';
begin
  if me is null then return 'Please log in first.'; end if;
  ph := regexp_replace(coalesce(p_phone,''), '[^0-9]', '', 'g');
  ph := regexp_replace(ph, '^(260|0)', '');
  if ph !~ '^[79][5-7][0-9]{7}$' then return 'Enter a valid Airtel, MTN or Zamtel number.'; end if;
  if (select created_at from auth.users where id = me) < now() - interval '7 days'
    then return 'Codes can only be used on new accounts.'; end if;
  select user_id into ref from referral_codes where code = upper(trim(p_code));
  if ref is null then return 'That code was not found.'; end if;
  if ref = me then return 'You cannot use your own code.'; end if;
  perform record_device(p_device);
  if not exists (select 1 from referral_devices where device_hash = md5(p_device) and first_user = me)
    then return 'This device has already been used by another account.'; end if;
  if exists (select 1 from referral_devices where first_user = ref and ip = request_ip() and ip <> '')
    then st := 'flagged'; end if;
  insert into referrals(referred, referrer, phone, device_hash, ip, status)
  values (me, ref, ph, md5(p_device), request_ip(), st);
  return 'ok';
exception when unique_violation then
  return 'This account, number or device has already been referred.';
end $$;

create or replace function referral_summary() returns json
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); c text;
begin
  if me is null then return null; end if;
  insert into referral_codes values (me, upper(substr(md5(me::text || random()::text), 1, 8)))
    on conflict (user_id) do nothing;
  select code into c from referral_codes where user_id = me;
  return json_build_object(
    'code', c,
    'count', (select count(*) from referrals where referrer = me and status = 'credited'),
    'balance', (select count(*) from referrals where referrer = me and status = 'credited')
      - (select coalesce(sum(amount),0) from referral_payouts where user_id = me and status <> 'rejected'));
end $$;

create or replace function request_payout(p_method text, p_account text)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); bal int;
begin
  if me is null then return 'Please log in first.'; end if;
  if length(trim(coalesce(p_account,''))) < 8 then return 'Enter your mobile money or bank details.'; end if;
  perform pg_advisory_xact_lock(hashtext(me::text));
  bal := (referral_summary()->>'balance')::int;
  if bal < 20 then return 'You need at least K20 to withdraw.'; end if;
  insert into referral_payouts(user_id, amount, method, account) values (me, bal, p_method, trim(p_account));
  return 'ok';
end $$;

revoke execute on function record_device(text), claim_referral(text,text,text), referral_summary(), request_payout(text,text) from public, anon;
grant execute on function record_device(text), claim_referral(text,text,text), referral_summary(), request_payout(text,text) to authenticated;
