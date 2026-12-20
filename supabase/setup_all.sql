-- Savanna: ONE script that sets up everything (likes, comments, shares, reactions,
-- comment likes, notifications, verification, admin).
-- Paste the WHOLE thing into Supabase > SQL Editor > Run. Safe to run twice.

-- ===== social.sql =====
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

-- ===== social_v2.sql =====
-- Savanna: reactions (like, love, haha...), comment likes, admin list.
-- Run AFTER social.sql. Paste into Supabase > SQL Editor > Run.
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

-- ===== notifications.sql =====
-- Savanna: in-app notifications (reactions, comments, messages).
-- Paste this whole file into Supabase > SQL Editor > Run.
-- Safe to run more than once. It never deletes your data.
-- The triggers can never block a like, comment or message: if anything
-- inside them fails, the original action still goes through.

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  actor_id uuid references public.profiles(id) on delete set null,
  kind text not null check (kind in ('reaction', 'comment', 'message')),
  listing_id uuid references public.listings(id) on delete cascade,
  conversation_id uuid,
  body text,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists notifications_user_idx
  on public.notifications (user_id, created_at desc);

alter table public.notifications enable row level security;

drop policy if exists "notifs read own" on public.notifications;
create policy "notifs read own" on public.notifications
  for select to authenticated using (user_id = auth.uid());
drop policy if exists "notifs update own" on public.notifications;
create policy "notifs update own" on public.notifications
  for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "notifs delete own" on public.notifications;
create policy "notifs delete own" on public.notifications
  for delete to authenticated using (user_id = auth.uid());

grant select, delete on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;

-- 1) Someone reacted to your listing
create or replace function public.notify_on_reaction()
returns trigger language plpgsql security definer set search_path = public as $$
declare seller uuid;
begin
  begin
    select seller_id into seller from public.listings where id = new.listing_id;
    if seller is not null and seller <> new.user_id then
      delete from public.notifications
        where user_id = seller and actor_id = new.user_id
          and listing_id = new.listing_id and kind = 'reaction';
      insert into public.notifications (user_id, actor_id, kind, listing_id, body)
        values (seller, new.user_id, 'reaction', new.listing_id,
                coalesce(new.reaction, 'like'));
    end if;
  exception when others then
    null;
  end;
  return new;
end $$;

drop trigger if exists trg_notify_reaction on public.listing_likes;
create trigger trg_notify_reaction after insert on public.listing_likes
  for each row execute function public.notify_on_reaction();

-- 2) Someone commented on your listing
create or replace function public.notify_on_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare seller uuid;
begin
  begin
    select seller_id into seller from public.listings where id = new.listing_id;
    if seller is not null and seller <> new.user_id then
      insert into public.notifications (user_id, actor_id, kind, listing_id, body)
        values (seller, new.user_id, 'comment', new.listing_id,
                left(new.body, 140));
    end if;
  exception when others then
    null;
  end;
  return new;
end $$;

drop trigger if exists trg_notify_comment on public.listing_comments;
create trigger trg_notify_comment after insert on public.listing_comments
  for each row execute function public.notify_on_comment();

-- 3) Someone messaged you (one notification per chat, showing the latest)
create or replace function public.notify_on_message()
returns trigger language plpgsql security definer set search_path = public as $$
declare rcpt uuid;
begin
  begin
    select case when c.buyer_id = new.sender_id then c.seller_id else c.buyer_id end
      into rcpt
      from public.conversations c where c.id = new.conversation_id;
    if rcpt is not null and rcpt <> new.sender_id then
      delete from public.notifications
        where user_id = rcpt and conversation_id = new.conversation_id
          and kind = 'message' and read_at is null;
      insert into public.notifications (user_id, actor_id, kind, conversation_id, body)
        values (rcpt, new.sender_id, 'message', new.conversation_id,
                coalesce(nullif(left(new.body, 140), ''), 'Sent an attachment'));
    end if;
  exception when others then
    null;
  end;
  return new;
end $$;

drop trigger if exists trg_notify_message on public.messages;
create trigger trg_notify_message after insert on public.messages
  for each row execute function public.notify_on_message();

-- Live updates: lets the app show the bell badge instantly.
do $$
begin
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime'
                   and schemaname = 'public' and tablename = 'notifications') then
    alter publication supabase_realtime add table public.notifications;
  end if;
exception when others then
  null;
end $$;

-- Check: should show 3 rows (one per trigger).
select tgname from pg_trigger
where tgname in ('trg_notify_reaction', 'trg_notify_comment', 'trg_notify_message');

-- ===== verification.sql =====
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
