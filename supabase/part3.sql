-- PART 3 of 4. Run after part 2.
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
