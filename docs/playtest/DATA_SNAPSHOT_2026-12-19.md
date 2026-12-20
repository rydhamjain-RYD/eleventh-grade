# Play data snapshot: 2026-12-19

Copied from the Supabase table `play_events` (project `eleventh-grade-playtest`). Times are IST.
The live data stays in Supabase; export CSV from Table Editor > play_events for the full log.

## Player

| Field | Value |
|---|---|
| Name | rydham (typed in the feedback form) |
| Player id (first 6) | db3c9f |
| Platform | Web (browser build) |
| First event | 2026-12-19 about 13:05 IST (worked out from the time-played counter) |
| Last event recorded | 2026-12-19 13:26 IST (heartbeat) |
| Time played shown by the game | 1,026 seconds at the feedback event (the page had been open for part of that time before play) |

## Events (non-heartbeat)

| id | time (IST) | event | fight | result | fight seconds | played (s) | rating | comment |
|---|---|---|---|---|---|---|---|---|
| 26 | 2026-12-19 13:21:40 | fight_end | act1_bunty | lost | 69.6 | 1005 | | |
| 27 | 2026-12-19 13:22:01 | feedback | act1_bunty | | | 1026 | 5 | crazy |

## Notes
- Heartbeat rows (every 30 s) make up the rest of the table and carry the running time played.
- The first `session_start` row of this player was removed when I cleaned out my own test data, so the start time above is taken from the heartbeats.
- This is one player (the project owner). It is not a 5-tester study; the other four testers still need to play.
