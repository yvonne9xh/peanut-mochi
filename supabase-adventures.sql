-- Peanut & Mochi: adventure calendar tables.
-- Run once in Supabase: SQL Editor > New query > paste > Run.
-- Same privacy as your notes: only someone with your room code can see these rows.

create table if not exists public.trips (
  id uuid primary key default gen_random_uuid(),
  room text not null,
  title text not null check (char_length(title) between 1 and 80),
  place text check (char_length(place) <= 80),
  emoji text check (char_length(emoji) <= 16),
  start_date date not null,
  end_date date not null,
  created_by text,
  created_at timestamptz not null default now(),
  check (end_date >= start_date and end_date - start_date <= 120)
);

create table if not exists public.trip_items (
  id uuid primary key default gen_random_uuid(),
  room text not null,
  trip_id uuid not null references public.trips(id) on delete cascade,
  day date,
  time text check (char_length(time) <= 20),
  text text not null check (char_length(text) between 1 and 300),
  done boolean not null default false,
  added_by text,
  created_at timestamptz not null default now()
);
create index if not exists trip_items_trip_id on public.trip_items(trip_id);

alter table public.trips enable row level security;
alter table public.trip_items enable row level security;

drop policy if exists "same room" on public.trips;
create policy "same room" on public.trips for all to anon
  using (room = current_setting('request.headers', true)::json ->> 'x-room')
  with check (room = current_setting('request.headers', true)::json ->> 'x-room');

drop policy if exists "same room" on public.trip_items;
create policy "same room" on public.trip_items for all to anon
  using (room = current_setting('request.headers', true)::json ->> 'x-room')
  with check (room = current_setting('request.headers', true)::json ->> 'x-room');

grant select, insert, update, delete on public.trips, public.trip_items to anon;
