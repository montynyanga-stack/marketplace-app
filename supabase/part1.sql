-- PART 1 of 4. Run this first.
-- Savanna: likes, comments and shares.
-- Paste this whole file into Supabase > SQL Editor > Run.
-- Safe to run more than once. It never deletes data.

create table if not exists public.listing_likes (
  listing_id uuid not null references public.listings(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (listing_id, user_id)
);

create table if not exists public.listing_comments (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default now()
);

create table if not exists public.listing_shares (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);

create index if not exists listing_comments_listing_idx on public.listing_comments (listing_id, created_at);
create index if not exists listing_shares_listing_idx on public.listing_shares (listing_id);

alter table public.listing_likes enable row level security;
alter table public.listing_comments enable row level security;
alter table public.listing_shares enable row level security;

drop policy if exists "likes read" on public.listing_likes;
create policy "likes read" on public.listing_likes for select using (true);
drop policy if exists "likes add own" on public.listing_likes;
create policy "likes add own" on public.listing_likes for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "likes remove own" on public.listing_likes;
create policy "likes remove own" on public.listing_likes for delete to authenticated using (user_id = auth.uid());

drop policy if exists "comments read" on public.listing_comments;
create policy "comments read" on public.listing_comments for select using (true);
drop policy if exists "comments add own" on public.listing_comments;
create policy "comments add own" on public.listing_comments for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "comments remove own" on public.listing_comments;
create policy "comments remove own" on public.listing_comments for delete to authenticated using (user_id = auth.uid());

drop policy if exists "shares add own" on public.listing_shares;
create policy "shares add own" on public.listing_shares for insert to authenticated with check (user_id = auth.uid());

grant select on public.listing_likes, public.listing_comments to anon, authenticated;
grant insert, delete on public.listing_likes, public.listing_comments to authenticated;
grant insert on public.listing_shares to authenticated;

-- Counts for the feed. Only created if you do not already have feed_counts.
do $$
begin
  if not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                 where n.nspname = 'public' and p.proname = 'feed_counts') then
    execute $f$
      create function public.feed_counts(p_ids uuid[])
      returns table (listing_id uuid, likes bigint, comments bigint, shares bigint, views bigint, liked boolean)
      language sql stable security definer set search_path = public as $q$
        select l.id,
          (select count(*) from public.listing_likes x where x.listing_id = l.id),
          (select count(*) from public.listing_comments x where x.listing_id = l.id),
          (select count(*) from public.listing_shares x where x.listing_id = l.id),
          0::bigint,
          exists (select 1 from public.listing_likes x where x.listing_id = l.id and x.user_id = auth.uid())
        from public.listings l
        where l.id = any (p_ids)
      $q$
    $f$;
    execute 'grant execute on function public.feed_counts(uuid[]) to anon, authenticated';
  end if;
end $$;
