-- Savanna: push-notification foundation (devices, preferences, outbox).
-- Paste into Supabase > SQL Editor > Run. Safe to run more than once. Deletes nothing.
-- Reuses the existing public.notifications table (in-app history stays the source of truth).

-- ---------- 1. Devices (FCM tokens) ----------
create table if not exists public.user_devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  fcm_token text not null,
  platform text not null default 'android',
  device_name text,
  is_active boolean not null default true,
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists user_devices_token_key on public.user_devices (fcm_token);
create index if not exists user_devices_user_idx on public.user_devices (user_id) where is_active;
alter table public.user_devices enable row level security;
drop policy if exists "devices read own" on public.user_devices;
create policy "devices read own" on public.user_devices for select to authenticated
  using (user_id = auth.uid());
grant select on public.user_devices to authenticated;   -- writes only through the two functions below

-- Register (or take over, e.g. after switching accounts) a device token for the signed-in user.
create or replace function public.register_device(p_token text, p_platform text default 'android', p_name text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if p_token is null or char_length(p_token) < 20 then raise exception 'bad token'; end if;
  insert into public.user_devices (user_id, fcm_token, platform, device_name, is_active)
  values (auth.uid(), p_token, coalesce(p_platform, 'android'), p_name, true)
  on conflict (fcm_token) do update
    set user_id = auth.uid(), platform = excluded.platform, device_name = excluded.device_name,
        is_active = true, last_seen_at = now(), updated_at = now();
end $$;

-- On logout: stop pushing this device to this account (the token itself stays on the phone).
create or replace function public.deactivate_device(p_token text)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.user_devices set is_active = false, updated_at = now()
  where fcm_token = p_token and user_id = auth.uid();
end $$;
revoke all on function public.register_device(text, text, text) from public, anon;
revoke all on function public.deactivate_device(text) from public, anon;
grant execute on function public.register_device(text, text, text) to authenticated;
grant execute on function public.deactivate_device(text) to authenticated;

-- ---------- 2. Preferences ----------
create table if not exists public.notification_preferences (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  push_enabled boolean not null default true,
  chat_notifications boolean not null default true,
  marketplace_notifications boolean not null default true,
  like_notifications boolean not null default true,
  comment_notifications boolean not null default true,
  verification_notifications boolean not null default true,
  referral_notifications boolean not null default true,
  payment_notifications boolean not null default true,
  system_notifications boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table public.notification_preferences enable row level security;
drop policy if exists "prefs read own" on public.notification_preferences;
create policy "prefs read own" on public.notification_preferences for select to authenticated
  using (user_id = auth.uid());
drop policy if exists "prefs add own" on public.notification_preferences;
create policy "prefs add own" on public.notification_preferences for insert to authenticated
  with check (user_id = auth.uid());
drop policy if exists "prefs update own" on public.notification_preferences;
create policy "prefs update own" on public.notification_preferences for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update on public.notification_preferences to authenticated;

-- ---------- 3. Notifications: extra safe fields (existing columns are kept) ----------
alter table public.notifications add column if not exists title text;
alter table public.notifications add column if not exists data jsonb not null default '{}'::jsonb;
alter table public.notifications add column if not exists dedupe_key text;
create unique index if not exists notifications_dedupe_key on public.notifications (user_id, dedupe_key)
  where dedupe_key is not null;

-- ---------- 4. Outbox: every new notification is queued for push ----------
create table if not exists public.push_outbox (
  id bigint generated always as identity primary key,
  notification_id uuid not null unique references public.notifications(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','sent','skipped','failed')),
  attempts int not null default 0,
  next_attempt_at timestamptz not null default now(),
  last_error text,
  created_at timestamptz not null default now(),
  processed_at timestamptz
);
create index if not exists push_outbox_due_idx on public.push_outbox (next_attempt_at) where status = 'pending';
alter table public.push_outbox enable row level security;   -- no policies: only the backend (service role) can touch it

create or replace function public.queue_push()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    insert into public.push_outbox (notification_id) values (new.id) on conflict do nothing;
  exception when others then
    null;   -- never block the original event
  end;
  return new;
end $$;
drop trigger if exists trg_queue_push on public.notifications;
create trigger trg_queue_push after insert on public.notifications
  for each row execute function public.queue_push();

-- ---------- 5. Schedule the sender (do this AFTER deploying the send-push function) ----------
-- 1) Supabase > Database > Extensions: enable pg_cron and pg_net.
-- 2) Replace PROJECT-REF and YOUR-SECRET (same value as the PUSH_FUNCTION_SECRET secret), then run:
--
-- select cron.schedule('savanna-send-push', '* * * * *', $$
--   select net.http_post(
--     url := 'https://PROJECT-REF.supabase.co/functions/v1/send-push',
--     headers := jsonb_build_object('Content-Type','application/json','x-push-secret','YOUR-SECRET'),
--     body := '{}'::jsonb);
-- $$);
