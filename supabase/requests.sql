-- Savanna: buyer requests ("Wanted") + seller offers.
-- Paste into Supabase > SQL Editor > Run. Safe to run more than once.
-- Buyers post what they need. Every seller with an active listing in that category gets a
-- notification. Sellers reply with an offer (one of their listings). The buyer picks who to chat with.

create table if not exists public.buyer_requests (
  id uuid primary key default gen_random_uuid(),
  buyer_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  category_id uuid references public.categories(id) on delete set null,
  title text not null check (char_length(btrim(title)) between 3 and 120),
  details text check (details is null or char_length(details) <= 1000),
  budget numeric check (budget is null or budget >= 0),
  location_id uuid references public.locations(id) on delete set null,
  status text not null default 'open' check (status in ('open','closed')),
  created_at timestamptz not null default now()
);
create index if not exists buyer_requests_open_idx on public.buyer_requests (status, created_at desc);
alter table public.buyer_requests enable row level security;

drop policy if exists "requests read" on public.buyer_requests;
create policy "requests read" on public.buyer_requests for select to authenticated
  using (status = 'open' or buyer_id = auth.uid());
drop policy if exists "requests add" on public.buyer_requests;
create policy "requests add" on public.buyer_requests for insert to authenticated
  with check (buyer_id = auth.uid() and status = 'open');
drop policy if exists "requests close own" on public.buyer_requests;
create policy "requests close own" on public.buyer_requests for update to authenticated
  using (buyer_id = auth.uid()) with check (buyer_id = auth.uid());
grant select, insert on public.buyer_requests to authenticated;
grant update (status) on public.buyer_requests to authenticated;

create table if not exists public.request_offers (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.buyer_requests(id) on delete cascade,
  seller_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  listing_id uuid not null references public.listings(id) on delete cascade,
  message text check (message is null or char_length(message) <= 500),
  created_at timestamptz not null default now(),
  unique (request_id, seller_id)
);
alter table public.request_offers enable row level security;

drop policy if exists "offers read" on public.request_offers;
create policy "offers read" on public.request_offers for select to authenticated
  using (seller_id = auth.uid()
         or exists (select 1 from public.buyer_requests r where r.id = request_id and r.buyer_id = auth.uid()));
drop policy if exists "offers add" on public.request_offers;
create policy "offers add" on public.request_offers for insert to authenticated
  with check (
    seller_id = auth.uid()
    and exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid())
    and exists (select 1 from public.buyer_requests r
                where r.id = request_id and r.status = 'open' and r.buyer_id <> auth.uid())
  );
drop policy if exists "offers delete own" on public.request_offers;
create policy "offers delete own" on public.request_offers for delete to authenticated
  using (seller_id = auth.uid());
grant select, insert, delete on public.request_offers to authenticated;

-- Notifications get two new kinds and a link to the request.
alter table public.notifications add column if not exists request_id uuid
  references public.buyer_requests(id) on delete cascade;
do $$
declare c record;
begin
  for c in select conname from pg_constraint
           where conrelid = 'public.notifications'::regclass and contype = 'c'
             and pg_get_constraintdef(oid) ilike '%kind%'
  loop
    execute format('alter table public.notifications drop constraint %I', c.conname);
  end loop;
end $$;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('reaction','comment','message','request','offer','order'));

-- A new request tells every seller who has an active listing in that category.
create or replace function public.notify_on_request()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    if new.category_id is not null then
      insert into public.notifications (user_id, actor_id, kind, request_id, body)
      select distinct l.seller_id, new.buyer_id, 'request', new.id, new.title
      from public.listings l
      where l.category_id = new.category_id and l.status = 'active'
        and l.seller_id <> new.buyer_id;
    end if;
  exception when others then
    null;
  end;
  return new;
end $$;
drop trigger if exists trg_notify_request on public.buyer_requests;
create trigger trg_notify_request after insert on public.buyer_requests
  for each row execute function public.notify_on_request();

-- A new offer tells the buyer.
create or replace function public.notify_on_offer()
returns trigger language plpgsql security definer set search_path = public as $$
declare buyer uuid; ttl text;
begin
  begin
    select buyer_id, title into buyer, ttl from public.buyer_requests where id = new.request_id;
    if buyer is not null and buyer <> new.seller_id then
      insert into public.notifications (user_id, actor_id, kind, request_id, listing_id, body)
      values (buyer, new.seller_id, 'offer', new.request_id, new.listing_id, ttl);
    end if;
  exception when others then
    null;
  end;
  return new;
end $$;
drop trigger if exists trg_notify_offer on public.request_offers;
create trigger trg_notify_offer after insert on public.request_offers
  for each row execute function public.notify_on_offer();
