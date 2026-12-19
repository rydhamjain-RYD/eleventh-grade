-- Run once in Supabase: SQL Editor > New query > paste > Run.
create table if not exists public.play_events (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),   -- when it happened (game time)
  player_id text not null,                          -- random id per device
  player_name text not null default '',             -- nickname they typed
  session_id text not null,
  event text not null check (event in ('session_start','heartbeat','fight_end','feedback')),
  fight text,
  won boolean,
  fight_seconds real,
  dmg_dealt int,
  dmg_taken int,
  play_seconds int not null default 0,              -- how long they have played this session (duration)
  step int,
  act int,
  rating int check (rating between 1 and 5),        -- 1-5 stars, event = 'feedback'
  comment text check (char_length(comment) <= 500), -- free-text feedback, event = 'feedback'
  build text,
  os text
);

alter table public.play_events enable row level security;

-- Projects created without "grant API access to new tables" need this explicit permission.
grant usage on schema public to anon;
grant insert on public.play_events to anon;

-- The game (anon key) may only INSERT. Nobody can read or change rows with that key.
create policy "game can insert play events" on public.play_events
  for insert to anon with check (true);

-- One row per player: name, sessions, time played, ratings. Read it in the Supabase dashboard.
create or replace view public.player_summary as
select e.player_id,
       max(nullif(e.player_name, '')) as player_name,
       count(distinct e.session_id) as sessions,
       (select coalesce(sum(t.secs), 0) from (
          select max(x.play_seconds) as secs from public.play_events x
          where x.player_id = e.player_id group by x.session_id) t) as total_play_seconds,
       count(*) filter (where e.event = 'fight_end') as fights_played,
       count(*) filter (where e.event = 'fight_end' and e.won) as fights_won,
       round(avg(e.rating) filter (where e.event = 'feedback'), 1) as avg_rating,
       string_agg(e.comment, ' | ') filter (where e.event = 'feedback' and e.comment <> '') as feedback,
       min(e.created_at) as first_seen,
       max(e.created_at) as last_seen
from public.play_events e
group by e.player_id;
