# Play data snapshot: read on 2026-12-20

Source: Supabase table `play_events` (project `eleventh-grade-playtest`). All times are IST.
Each row below is one browser/device ("player id"), not a verified person: the same person on two devices
would appear twice, and nobody is identified beyond the nickname they typed.

## Time frame
First event: 2026-12-19 13:06 IST. Last event: 2026-12-19 14:42 IST. Nothing recorded after that.

## Players

| # | Player id (first 6) | Name given | Platform | Sessions | First seen | Last seen | Time played (s) | Fights finished | Rating | Feedback |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | db3c9f | rydham | Web | 1 | 2026-12-19 13:06 | 2026-12-19 13:28 | 1391 | 1 (lost) | 5 | "crazy" |
| 2 | f0dbe2 | Rydham | Web | 2 | 2026-12-19 14:26 | 2026-12-19 14:27 | 0 | 0 | none | none |
| 3 | 2ef8b3 | Atyul | Web | 1 | 2026-12-19 14:42 | 2026-12-19 14:42 | 29 | 0 | none | none |

## What this shows
- 3 distinct browsers/devices, 4 sessions, 1 piece of feedback (rating 5, "crazy").
- Players 2 and 3 started a session but left before finishing the first fight, so they never saw the feedback form.
- Player 1's time played counts the page being open before they started fighting, so it is higher than real play time.
- Player 1's first `session_start` row was removed when I deleted my own test row, so its first-seen time comes from later rows.

## Not yet covered
Your assignment asks for at least 5 testers. With Harsh Malani's in-person feedback (below) that makes 4, so one more real session, with feedback, is still needed. Two of the three game-recorded players left without giving feedback.

## Feedback recorded in person (not captured by the game)

| Name | How it was gathered | What was said |
|---|---|---|
| Harsh Malani | Played in front of the project owner, who recorded what he said afterwards | Called the game amazing as a web app, but said it does not work properly on a phone (no details given). No date, rating or device model was recorded. |

This is not in the Supabase table, so the table still shows 3 players. Counting Harsh, the project has 4 testers' worth of evidence so far, but only 3 of them are game-recorded.
