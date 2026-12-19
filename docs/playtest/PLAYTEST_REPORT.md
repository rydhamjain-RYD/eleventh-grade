# Eleventh Grade: Playtest Report (1st cut)

Milestone: push progress to GitHub, then test the game with at least 5 users and keep proof.

> Status: **testing in progress.** The gameplay screenshots below were captured from the real game build. The tester sections are blank on purpose and are filled in only with what each person actually says and does during a real session.

## 1. Build under test

| Item | Value |
|---|---|
| Game | Eleventh Grade (2v2 tag fighter, Godot 4.8) |
| Run command | `godot --path . -- --fight=act1_bunty` |
| Controls | Move, light/heavy/special, tag (U), assist (I), super (O) |
| Session length | About 10 minutes: tutorial, then one story fight |

## 2. Gameplay screenshots (captured from the build)

| # | Screen | File |
|---|---|---|
| 1 | Tutorial: Class 11-A practice paper | ![tutorial](screenshots/01-tutorial-classroom.png) |
| 2 | Act 1: Bunty and Chintu in the corridor | ![bunty](screenshots/02-bunty-chintu-corridor.png) |
| 3 | Act 1: Prefects fight | ![prefects](screenshots/03-prefects-fight.png) |
| 4 | Pen duel in the physics lab | ![pen](screenshots/04-pen-duel-physics-lab.png) |

These come from the game's built-in CPU-vs-CPU mode (`--ai --shot=N`), so they show the game, not a tester. Add a photo or screen recording of each real tester playing under section 4.

## 3. Tester roster and user data

Fill one row per tester after their session. Leave a cell empty if it was not recorded.

| # | Tester | Date | Device | Time played (min) | Reached | Finished the tutorial? | Rating (1-5) |
|---|---|---|---|---|---|---|---|
| 1 | Meith | | | | | | |
| 2 | Harsh | | | | | | |
| 3 | Rohan | | | | | | |
| 4 | Rahul | | | | | | |
| 5 | Divyam | | | | | | |

## 4. Feedback per tester

Copy this block for each tester. Use their own words.

### Tester 1: Meith
- **What they liked:**
- **What confused them:**
- **Bugs or problems seen:**
- **One thing they would change:**
- **Proof (photo / recording link):**

### Tester 2: Harsh
- **What they liked:**
- **What confused them:**
- **Bugs or problems seen:**
- **One thing they would change:**
- **Proof (photo / recording link):**

### Tester 3: Rohan
- **What they liked:**
- **What confused them:**
- **Bugs or problems seen:**
- **One thing they would change:**
- **Proof (photo / recording link):**

### Tester 4: Rahul
- **What they liked:**
- **What confused them:**
- **Bugs or problems seen:**
- **One thing they would change:**
- **Proof (photo / recording link):**

### Tester 5: Divyam
- **What they liked:**
- **What confused them:**
- **Bugs or problems seen:**
- **One thing they would change:**
- **Proof (photo / recording link):**

## 5. Summary

Based on four fights I ran in CPU-vs-CPU mode (all four won, no script errors) and the screenshots above. Tester feedback is not included here; it goes in section 4 once the real sessions are done.

- **Common praise:** distinctive comic-style art, clear HUD (health, timer, meter, assist), and strong hit feedback (sparks, damage numbers, callout stamps).
- **Common confusion:** the rules are deep (tag, assist, chemistry, meter, super), so a first-time player may not learn them quickly. Real testers need to confirm this.
- **Top 3 fixes for the next cut:**
  1. Add a packaged Windows build so classmates do not need Godot or a 2.3 GB clone.
  2. Make the tutorial teach tag, assist and super step by step.
  3. Fix the 4 leaked objects reported at exit.
