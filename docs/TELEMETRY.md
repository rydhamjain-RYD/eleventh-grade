# Player data (telemetry) setup

The game can store play data in a Supabase (Postgres) table. It is **opt-in**: on first launch the player sees a
"Help us test the game" prompt with an optional nickname. If they say no, nothing is sent.

**What is stored** (table `play_events`): random player id, optional nickname, session id, event
(`session_start`, `heartbeat` every 30 s, `fight_end`), fight id, win/lose, fight seconds, damage dealt/taken,
campaign step/act, total seconds played, build, OS. No passwords or personal details.

**It never runs** in dev/test runs (`--nosave`, `--quit`, `--shot`, `--e2e`, headless) or when no config file exists.

## One-time setup (about 5 minutes)

1. Create a free project at https://supabase.com (you do this; it needs your account).
2. In the project: **SQL Editor > New query**, paste `docs/telemetry.sql`, click **Run**.
3. **Project Settings > API**: copy the **Project URL** and the **anon public** key (never the service_role key).
4. Copy `scripts/autoload/telemetry.example.cfg` to `scripts/autoload/telemetry.cfg` and paste the two values.
5. Play once (answer **Yes**), then open **Table Editor > play_events**: you should see a `session_start` row.

The anon key can only INSERT (row-level security), so it is safe inside a shipped game. `telemetry.cfg` is
git-ignored so keys are not pushed; copy it into any build you give to testers.

## Reading the data for your report

- **Table Editor > play_events**: every event.
- **Table Editor > player_summary**: one row per player (sessions, longest session, fights played/won).
- Export CSV from either table (top right) and paste it into the playtest report.

## Force-test it

`godot --path . -- --telemetrytest` runs telemetry even in a dev run.

## Ratings and feedback
After a player's first fight (and then every 4th) the game shows "How was the game?": a 1-5 rating, optional name and
a comment (max 400 characters). It is stored as an event `feedback` with `rating` and `comment`.
`player_summary` shows per player: name, sessions, total play seconds, fights, average rating and all comments.
Test the form without playing: `godot --path . -- --telemetrytest --feedbacktest`.
