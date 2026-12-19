-- Run once in Supabase: SQL Editor > New query > paste > Run.
create table if not exists public.play_events (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  player_id text not null,
  player_name text not null default '',
  session_id text not null,
  event text not null check (event in ('session_start','heartbeat','fight_end')),
  fight text,
  won boolean,
  fight_seconds real,
  dmg_dealt int,
  dmg_taken int,
  play_seconds int not null default 0,
  step int,
  act int,
  build text,
  os text
);

alter table public.play_events enable row level security;

-- The game (anon key) may only INSERT. Nobody can read or change rows with that key.
create policy "game can insert play events" on public.play_events
  for insert to anon with check (true);

-- Handy views for the report (the dashboard / service role can read them).
create or replace view public.player_summary as
select player_id,
       max(nullif(player_name, '')) as player_name,
       count(distinct session_id) as sessions,
       max(play_seconds) as longest_session_seconds,
       count(*) filter (where event = 'fight_end') as fights_played,
       count(*) filter (where event = 'fight_end' and won) as fights_won,
       min(created_at) as first_seen,
       max(created_at) as last_seen
from public.play_events
group by player_id;
