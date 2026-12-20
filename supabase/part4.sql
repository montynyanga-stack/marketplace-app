-- PART 4 of 4. Run last.
-- Savanna: seller verification (blue tick).
-- Paste into Supabase > SQL Editor > Run. Safe to run more than once.

alter table public.profiles add column if not exists is_verified boolean not null default false;
alter table public.profiles add column if not exists verified_at timestamptz;

-- Nobody can give themselves the tick from the app. Only you, in the SQL editor.
create or replace function public.protect_verified() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then
    if tg_op = 'INSERT' then
      new.is_verified := false;
      new.verified_at := null;
    elsif new.is_verified is distinct from old.is_verified then
      new.is_verified := old.is_verified;
      new.verified_at := old.verified_at;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists protect_verified on public.profiles;
create trigger protect_verified before insert or update on public.profiles
  for each row execute function public.protect_verified();

create table if not exists public.verification_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  id_path text not null,
  note text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  admin_note text,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);
alter table public.verification_requests enable row level security;
drop policy if exists "verify read own" on public.verification_requests;
create policy "verify read own" on public.verification_requests for select to authenticated using (user_id = auth.uid());
drop policy if exists "verify add own" on public.verification_requests;
create policy "verify add own" on public.verification_requests for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending');
grant select, insert on public.verification_requests to authenticated;

-- Private storage for ID photos (not public).
insert into storage.buckets (id, name, public) values ('verification', 'verification', false)
  on conflict (id) do nothing;
drop policy if exists "verification upload own" on storage.objects;
create policy "verification upload own" on storage.objects for insert to authenticated
  with check (bucket_id = 'verification' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "verification read own" on storage.objects;
create policy "verification read own" on storage.objects for select to authenticated
  using (bucket_id = 'verification' and (storage.foldername(name))[1] = auth.uid()::text);

-- You approve or reject from the SQL editor (not callable from the app):
--   select public.approve_verification('USER-ID-HERE');
--   select public.reject_verification('USER-ID-HERE', 'Photo was blurry');
-- To see who is waiting:  select * from public.verification_requests where status = 'pending';
-- To view a document: Storage > verification > open the user's folder.
create or replace function public.approve_verification(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set is_verified = true, verified_at = now() where id = p_user;
  update public.verification_requests set status = 'approved', reviewed_at = now()
    where user_id = p_user and status = 'pending';
end $$;
create or replace function public.reject_verification(p_user uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.verification_requests set status = 'rejected', admin_note = p_reason, reviewed_at = now()
    where user_id = p_user and status = 'pending';
end $$;
revoke all on function public.approve_verification(uuid) from public, anon, authenticated;
revoke all on function public.reject_verification(uuid, text) from public, anon, authenticated;
