-- Savanna: seller location (anti-scam). Sellers must share their location before they can post.
-- Paste into Supabase > SQL Editor > Run. Safe to run more than once.
-- Needs public.is_app_admin() from support_verification.sql.
-- Only the seller and you (admins) can read it. Buyers never can.

create table if not exists public.seller_locations (
  user_id uuid primary key default auth.uid() references public.profiles(id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  updated_at timestamptz not null default now()
);
alter table public.seller_locations enable row level security;

drop policy if exists "seller location read" on public.seller_locations;
create policy "seller location read" on public.seller_locations for select to authenticated
  using (user_id = auth.uid() or public.is_app_admin());
drop policy if exists "seller location add" on public.seller_locations;
create policy "seller location add" on public.seller_locations for insert to authenticated
  with check (user_id = auth.uid());
drop policy if exists "seller location update" on public.seller_locations;
create policy "seller location update" on public.seller_locations for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update on public.seller_locations to authenticated;

-- To look up where a seller last was:
--   select * from public.seller_locations where user_id = 'USER-ID';
