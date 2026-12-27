-- Savanna: orders and anti-scam delivery.
-- Paste this whole file into Supabase > SQL Editor > Run.
-- Safe to run more than once. It never deletes your data.
--
-- The flow ("pay only when the rider brings the product"):
--   1. Buyer places an order            -> requested
--   2. Seller accepts (or declines)     -> accepted / declined
--   3. Seller hands the package to the rider -> dispatched
--   4. At handover the buyer pays the seller directly (call / mobile money).
--      Seller confirms the money arrived -> paid   (rider may now release it)
--   5. Buyer confirms the package arrived -> completed
--   Either side can cancel early or open a dispute. Disputes wait for the owner.
-- Every step is saved in order_events, so a dispute can be checked later.
--
-- OWNER: orders and order_events can be read in Supabase > Table Editor.
-- To settle a dispute, update orders.status to 'completed' or 'cancelled'.

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid references public.listings(id) on delete set null,
  buyer_id uuid not null references public.profiles(id) on delete cascade,
  seller_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  price numeric not null,
  currency_code text not null default 'ZMW',
  quantity int not null default 1 check (quantity between 1 and 1000),
  method text not null default 'direct' check (method in ('direct', 'app')),
  fee numeric not null default 0,
  status text not null default 'requested'
    check (status in ('requested', 'accepted', 'dispatched', 'paid',
                      'completed', 'declined', 'cancelled', 'disputed')),
  delivery_address text not null check (char_length(delivery_address) between 5 and 300),
  note text check (char_length(note) <= 300),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists orders_buyer_idx on public.orders (buyer_id, created_at desc);
create index if not exists orders_seller_idx on public.orders (seller_id, created_at desc);

create table if not exists public.order_events (
  id bigint generated always as identity primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  actor_id uuid references public.profiles(id) on delete set null,
  action text not null,
  from_status text,
  to_status text,
  note text,
  created_at timestamptz not null default now()
);
create index if not exists order_events_order_idx on public.order_events (order_id, id);

alter table public.orders enable row level security;
alter table public.order_events enable row level security;

drop policy if exists "orders read parties" on public.orders;
create policy "orders read parties" on public.orders
  for select to authenticated
  using (buyer_id = auth.uid() or seller_id = auth.uid()
         or exists (select 1 from public.app_admins a where a.user_id = auth.uid()));

drop policy if exists "order events read parties" on public.order_events;
create policy "order events read parties" on public.order_events
  for select to authenticated
  using (exists (select 1 from public.orders o
                 where o.id = order_id
                   and (o.buyer_id = auth.uid() or o.seller_id = auth.uid()
                        or exists (select 1 from public.app_admins a where a.user_id = auth.uid()))));

-- Nobody changes orders directly. Only the two functions below can.
revoke all on public.orders, public.order_events from anon, authenticated;
grant select on public.orders, public.order_events to authenticated;

-- Notifications get a new kind and a link to the order.
alter table public.notifications add column if not exists order_id uuid
  references public.orders(id) on delete cascade;
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('reaction', 'comment', 'message', 'request', 'offer', 'order')) not valid;

-- Writes a notification. Never blocks the order step if it fails.
create or replace function public.order_notify(p_to uuid, p_actor uuid, p_order uuid,
                                               p_listing uuid, p_body text)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications (user_id, actor_id, kind, listing_id, order_id, body)
  values (p_to, p_actor, 'order', p_listing, p_order, p_body);
exception when others then
  null;
end $$;

-- 1. Place an order (the buyer pays nothing here)
create or replace function public.place_order(p_listing uuid, p_qty int, p_address text, p_note text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  l record;
  oid uuid;
begin
  if me is null then raise exception 'login'; end if;
  select id, seller_id, title, price, currency_code into l
    from public.listings where id = p_listing;
  if not found then raise exception 'no_listing'; end if;
  if l.seller_id = me then raise exception 'own_listing'; end if;
  if coalesce(l.price, 0) <= 0 then raise exception 'ask_price'; end if;
  if char_length(trim(coalesce(p_address, ''))) < 5 then raise exception 'address'; end if;
  if exists (select 1 from public.orders o
             where o.listing_id = p_listing and o.buyer_id = me
               and o.status in ('requested', 'accepted', 'dispatched', 'paid')) then
    raise exception 'already_ordered';
  end if;

  insert into public.orders (listing_id, buyer_id, seller_id, title, price, currency_code,
                             quantity, delivery_address, note)
  values (l.id, me, l.seller_id, l.title, l.price, coalesce(l.currency_code, 'ZMW'),
          greatest(1, least(coalesce(p_qty, 1), 1000)),
          left(trim(p_address), 300), nullif(left(trim(coalesce(p_note, '')), 300), ''))
  returning id into oid;

  insert into public.order_events (order_id, actor_id, action, from_status, to_status, note)
  values (oid, me, 'placed', null, 'requested', nullif(left(trim(coalesce(p_note, '')), 300), ''));

  perform public.order_notify(l.seller_id, me, oid, l.id,
                              'New order for "' || l.title || '". Open it to accept or decline.');
  return oid;
end $$;

-- 2. Move an order forward.
-- Actions: accept, decline, dispatch, confirm_paid, confirm_received, cancel, dispute
create or replace function public.order_action(p_order uuid, p_action text, p_note text default null)
returns text language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  o public.orders;
  v_buyer boolean;
  v_seller boolean;
  v_to text;
  v_msg text;
  v_note text := nullif(left(trim(coalesce(p_note, '')), 300), '');
begin
  if me is null then raise exception 'login'; end if;
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'no_order'; end if;
  v_buyer := (o.buyer_id = me);
  v_seller := (o.seller_id = me);
  if not (v_buyer or v_seller) then raise exception 'not_yours'; end if;

  if p_action = 'accept' and v_seller and o.status = 'requested' then
    v_to := 'accepted'; v_msg := 'Your order was accepted.';
  elsif p_action = 'decline' and v_seller and o.status = 'requested' then
    v_to := 'declined'; v_msg := 'The seller declined your order.';
  elsif p_action = 'dispatch' and v_seller and o.status = 'accepted' then
    v_to := 'dispatched'; v_msg := 'Your package is with the rider. Pay the seller only when the rider arrives.';
  elsif p_action = 'confirm_paid' and v_seller and o.status = 'dispatched' then
    v_to := 'paid'; v_msg := 'The seller confirmed your payment. The rider can hand over your package. Tap "I received it" after.';
  elsif p_action = 'confirm_received' and v_buyer and o.status = 'paid' then
    v_to := 'completed'; v_msg := 'The buyer confirmed delivery. The order is complete.';
  elsif p_action = 'cancel' and v_buyer and o.status in ('requested', 'accepted') then
    v_to := 'cancelled'; v_msg := 'The buyer cancelled the order.';
  elsif p_action = 'cancel' and v_seller and o.status = 'accepted' then
    v_to := 'cancelled'; v_msg := 'The seller cancelled the order.';
  elsif p_action = 'dispute' and o.status in ('accepted', 'dispatched', 'paid') then
    if v_note is null or char_length(v_note) < 5 then raise exception 'dispute_reason'; end if;
    v_to := 'disputed'; v_msg := 'A dispute was opened on your order. We will review it.';
  else
    raise exception 'not_allowed';
  end if;

  update public.orders set status = v_to, updated_at = now() where id = o.id;
  insert into public.order_events (order_id, actor_id, action, from_status, to_status, note)
  values (o.id, me, p_action, o.status, v_to, v_note);

  perform public.order_notify(case when v_buyer then o.seller_id else o.buyer_id end,
                              me, o.id, o.listing_id, v_msg);
  if v_to = 'disputed' then
    -- the person who opened it is told too
    perform public.order_notify(me, null, o.id, o.listing_id,
                                'Your dispute was recorded. We will review it.');
  end if;
  return v_to;
end $$;

revoke all on function public.order_notify(uuid, uuid, uuid, uuid, text) from public, anon, authenticated;
revoke all on function public.place_order(uuid, int, text, text) from public, anon;
revoke all on function public.order_action(uuid, text, text) from public, anon;
grant execute on function public.place_order(uuid, int, text, text) to authenticated;
grant execute on function public.order_action(uuid, text, text) to authenticated;
