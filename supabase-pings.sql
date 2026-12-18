-- Peanut & Mochi: phone pings (messages, crumbles, hugs, note alerts).
-- Why: ntfy.sh no longer accepts messages sent straight from a web page,
-- so the app now hands each ping to this database, and the database
-- sends it on to ntfy.sh from the server side.
-- Run once in Supabase: SQL Editor > New query > paste > Run.

create extension if not exists pg_net with schema extensions;

create table if not exists public.pings (
  id uuid primary key default gen_random_uuid(),
  room text not null,
  recipient text not null check (recipient in ('Peanut','Mochi')),
  message text not null check (char_length(message) between 1 and 500),
  tags text check (char_length(tags) <= 40),
  priority int not null default 3 check (priority between 1 and 5),
  click text check (click is null or (click like 'https://%' and char_length(click) <= 300)),
  created_at timestamptz not null default now()
);

alter table public.pings enable row level security;

drop policy if exists "same room" on public.pings;
create policy "same room" on public.pings for insert to anon
  with check (room = current_setting('request.headers', true)::json ->> 'x-room');

grant insert on public.pings to anon;

-- Sends the ping to ntfy.sh, then removes the row so nothing is kept.
-- The topic is worked out here from the room code, exactly as the app does,
-- so a ping can only ever reach Peanut's or Mochi's own topic for that room.
create or replace function public.send_ping() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare
  topic text := 'pm-' || left(encode(sha256(convert_to('pm|' || new.room, 'UTF8')), 'hex'), 16)
                || '-' || lower(new.recipient);
begin
  perform net.http_post(
    url := 'https://ntfy.sh/',
    body := jsonb_strip_nulls(jsonb_build_object(
      'topic', topic,
      'title', 'Peanut & Mochi',
      'message', new.message,
      'tags', case when new.tags is null then null else to_jsonb(string_to_array(new.tags, ',')) end,
      'priority', new.priority,
      'click', new.click
    )),
    headers := '{"Content-Type":"application/json"}'::jsonb
  );
  delete from public.pings where id = new.id;
  return null;
end $$;

revoke all on function public.send_ping() from public, anon, authenticated;

drop trigger if exists send_ping on public.pings;
create trigger send_ping after insert on public.pings
  for each row execute function public.send_ping();
