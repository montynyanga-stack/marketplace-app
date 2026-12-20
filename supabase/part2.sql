-- Savanna: reactions (like, love, haha...), comment likes, admin list.
-- PART 2 of 4. Run AFTER part 1. Paste into Supabase > SQL Editor > Run.
-- Safe to run more than once. It never deletes data.

-- 1. Reactions on posts
alter table public.listing_likes add column if not exists reaction text not null default 'like';
alter table public.listing_likes drop constraint if exists listing_likes_reaction_check;
alter table public.listing_likes add constraint listing_likes_reaction_check
  check (reaction in ('like','love','haha','wow','sad','angry'));
drop policy if exists "likes change own" on public.listing_likes;
create policy "likes change own" on public.listing_likes for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
grant update on public.listing_likes to authenticated;

-- 2. Likes on comments
create table if not exists public.comment_likes (
  comment_id uuid not null references public.listing_comments(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);
alter table public.comment_likes enable row level security;
drop policy if exists "comment likes read" on public.comment_likes;
create policy "comment likes read" on public.comment_likes for select using (true);
drop policy if exists "comment likes add own" on public.comment_likes;
create policy "comment likes add own" on public.comment_likes for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "comment likes remove own" on public.comment_likes;
create policy "comment likes remove own" on public.comment_likes for delete to authenticated using (user_id = auth.uid());
grant select on public.comment_likes to anon, authenticated;
grant insert, delete on public.comment_likes to authenticated;

create or replace function public.comment_like_counts(p_ids uuid[])
returns table (comment_id uuid, likes bigint, liked boolean)
language sql stable security definer set search_path = public as $$
  select c.id,
    (select count(*) from public.comment_likes x where x.comment_id = c.id),
    exists (select 1 from public.comment_likes x where x.comment_id = c.id and x.user_id = auth.uid())
  from public.listing_comments c
  where c.id = any (p_ids)
$$;
grant execute on function public.comment_like_counts(uuid[]) to anon, authenticated;

-- 3. Feed counts with reactions
drop function if exists public.feed_counts_v2(uuid[]);
create function public.feed_counts_v2(p_ids uuid[])
returns table (listing_id uuid, likes bigint, comments bigint, shares bigint, views bigint,
               liked boolean, my_reaction text, reactions jsonb)
language sql stable security definer set search_path = public as $$
  select l.id,
    (select count(*) from public.listing_likes x where x.listing_id = l.id),
    (select count(*) from public.listing_comments x where x.listing_id = l.id),
    (select count(*) from public.listing_shares x where x.listing_id = l.id),
    0::bigint,
    exists (select 1 from public.listing_likes x where x.listing_id = l.id and x.user_id = auth.uid()),
    (select x.reaction from public.listing_likes x where x.listing_id = l.id and x.user_id = auth.uid()),
    coalesce((select jsonb_object_agg(r.reaction, r.n)
              from (select reaction, count(*) as n from public.listing_likes x
                    where x.listing_id = l.id group by reaction) r), '{}'::jsonb)
  from public.listings l
  where l.id = any (p_ids)
$$;
grant execute on function public.feed_counts_v2(uuid[]) to anon, authenticated;

-- 4. Admin list (only these accounts see the testing tools)
create table if not exists public.app_admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.app_admins enable row level security;
drop policy if exists "admins read own" on public.app_admins;
create policy "admins read own" on public.app_admins for select to authenticated using (user_id = auth.uid());
grant select on public.app_admins to authenticated;

-- Makes the OLDEST account (the first one, normally yours) an admin so you see the testing tools.
insert into public.app_admins (user_id)
  select id from auth.users order by created_at asc limit 1
  on conflict do nothing;
