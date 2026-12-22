-- Savanna: Support chat + upgraded seller verification (NRC file + selfie + fee).
-- Paste into Supabase > SQL Editor > Run. Safe to run more than once.
-- Run AFTER the earlier setup scripts (it needs public.app_admins and public.verification_requests).

-- ---------- 1. Verification: selfie + two-step approval ----------
alter table public.verification_requests add column if not exists selfie_path text;
alter table public.verification_requests alter column id_path drop not null;
alter table public.verification_requests drop constraint if exists verification_requests_status_check;
alter table public.verification_requests add constraint verification_requests_status_check
  check (status in ('pending','approved','rejected','paid'));

-- Flow:  pending -> (you approve) approved -> seller pays ZMW 20 -> (you confirm) paid + blue tick
--   1. See who is waiting:
--        select r.user_id, p.full_name, r.created_at
--        from public.verification_requests r join public.profiles p on p.id = r.user_id
--        where r.status = 'pending';
--   2. View the files: Storage > verification > open the user's folder (NRC file + selfie).
--   3. Approve (the seller is then asked to pay ZMW 20):  select public.approve_verification('USER-ID');
--      or reject:                                          select public.reject_verification('USER-ID', 'Reason');
--   4. When the ZMW 20 has reached you:                    select public.confirm_verification_fee('USER-ID');
--   5. The database forgets the file names after your decision. Delete the files themselves:
--      Storage > verification > the user's folder > delete. (To list them first:
--        select name from storage.objects where bucket_id = 'verification'
--          and (storage.foldername(name))[1] = 'USER-ID';)
create or replace function public.approve_verification(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.verification_requests
    set status = 'approved', reviewed_at = now(), id_path = null, selfie_path = null
    where user_id = p_user and status = 'pending';
end $$;

create or replace function public.reject_verification(p_user uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.verification_requests
    set status = 'rejected', admin_note = p_reason, reviewed_at = now(), id_path = null, selfie_path = null
    where user_id = p_user and status = 'pending';
end $$;

create or replace function public.confirm_verification_fee(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set is_verified = true, verified_at = now() where id = p_user;
  update public.verification_requests set status = 'paid'
    where user_id = p_user and status = 'approved';
end $$;

revoke all on function public.approve_verification(uuid) from public, anon, authenticated;
revoke all on function public.reject_verification(uuid, text) from public, anon, authenticated;
revoke all on function public.confirm_verification_fee(uuid) from public, anon, authenticated;

-- ---------- 2. Support chat ----------
create or replace function public.is_app_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.app_admins where user_id = auth.uid());
$$;
grant execute on function public.is_app_admin() to authenticated;

create table if not exists public.support_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade, -- whose support chat this is
  sender_id uuid not null default auth.uid(),
  from_admin boolean not null default false,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists support_messages_user_idx on public.support_messages (user_id, created_at);
alter table public.support_messages enable row level security;

drop policy if exists "support read" on public.support_messages;
create policy "support read" on public.support_messages for select to authenticated
  using (user_id = auth.uid() or public.is_app_admin());

drop policy if exists "support send" on public.support_messages;
create policy "support send" on public.support_messages for insert to authenticated
  with check (
    sender_id = auth.uid()
    and ((user_id = auth.uid() and from_admin = false)
         or (from_admin = true and public.is_app_admin()))
  );
grant select, insert on public.support_messages to authenticated;

-- The admin inbox: one row per customer, newest conversation first.
create or replace function public.support_threads()
returns table (thread_user uuid, name text, last_body text, last_at timestamptz, last_from_admin boolean)
language sql stable security definer set search_path = public as $$
  select * from (
    select distinct on (m.user_id)
           m.user_id,
           coalesce(nullif(btrim(p.business_name), ''), p.full_name, 'Customer'),
           m.body, m.created_at, m.from_admin
    from public.support_messages m
    left join public.profiles p on p.id = m.user_id
    where public.is_app_admin()
    order by m.user_id, m.created_at desc
  ) t
  order by t.created_at desc;
$$;
grant execute on function public.support_threads() to authenticated;
