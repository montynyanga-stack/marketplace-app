-- Savanna: crash and error log. Paste into Supabase > SQL Editor > Run.
-- Safe to run more than once. It never deletes data.
-- The app writes a row when something crashes. Only admins can read them:
-- Supabase > Table Editor > error_logs (or SQL: select * from error_logs order by id desc).

create table if not exists public.error_logs (
  id bigint generated always as identity primary key,
  user_id uuid,
  message text not null check (char_length(message) <= 1000),
  stack text check (char_length(stack) <= 4000),
  platform text,
  created_at timestamptz not null default now()
);

alter table public.error_logs enable row level security;

drop policy if exists "log errors" on public.error_logs;
create policy "log errors" on public.error_logs
  for insert to anon, authenticated with check (true);

drop policy if exists "admins read logs" on public.error_logs;
create policy "admins read logs" on public.error_logs
  for select to authenticated
  using (exists (select 1 from public.app_admins a where a.user_id = auth.uid()));

grant insert on public.error_logs to anon, authenticated;
grant select on public.error_logs to authenticated;
