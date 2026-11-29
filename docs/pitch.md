# Last Signal: the 3-minute pitch

Written for the demo order of PR #317 (asteroid field → landing → surface run → chase → ridge → The Silence → "To be continued"). If #317 has not merged, `main` still opens on the pad and ends at the ridge: use the old order and drop the Silence beat.

**Before going on:** `tools/godot.sh --path . -- --demo`, sound on, delay multiplier at ×1.0 (press `=` if it was changed). Rehearse twice with a clock and one person playing.

## Talk track

Times are targets. #317 measures 148 s of game time on autoplay, before teach pauses and the end card. Stop talking when Houston says something that matters.

| Time | On screen | Say |
|---|---|---|
| 0:00 | Splash | "This is Last Signal. You are mission control on Earth. Your ship is so far away that every order you give arrives late. You and your ship are out of sync, and that is the whole game." |
| 0:10 | Asteroid field | "I press left now. Watch the ship: nothing. There it goes, a second later." |
| 0:22 | Queue and crosshair | "These are my orders still in flight. The yellow crosshair is where the ship will be. I am not steering the ship I see, I am steering the one that exists a second from now." |
| 0:35 | Landing | "Mars. I have to cut the engines before I touch down, because the order needs time to get there." |
| 0:55 | Surface run | "Same rule on the ground. React to a rock when you see it and you have already hit it. You drive early." |
| 1:18 | The Echo appears | "Something is waiting for us." (Then be quiet.) |
| 1:30 | Missile call | "We have no weapons. Earth can send one, but it takes nine seconds. So I do not aim where it is. I aim where it will be, and I use myself as bait." |
| 1:45 | Countdown | "Lead it into the lane... and get out." (Quiet for the impact.) |
| 1:55 | Ridge | (Silent. Let "they've taken someone" land.) |
| 2:05 | The Silence | "This is the final fight. The jammer adds delay. Knock out its nodes..." |
| 2:30 | 0.0 s IN SYNC | "...and for the first time in the whole game, nothing is late." |
| 2:38 | To be continued, end card | "Under the hood, every order goes through one delay engine. Last Signal: every order arrives late. Thank you." |

### If the missile misses

- **First miss, the chase is still on:** "That is the problem in one shot: I aimed at where it was, and nine seconds is a long time. Again." Call the next lane and keep driving.
- **The Echo gets away or catches the rover:** say "It got away. Out of sync cuts both ways." Do not restart. The demo carries on to a different ridge shot ("It is still out there"), then The Silence, so the ending is unchanged.
- **The Silence:** it cannot be lost in `--demo`, and it reaches IN SYNC by 30 s even if every shot misses. Keep talking.
- **Running over:** Shift+Enter (or F1) skips the current mission. The end card marks it SKIPPED.

## If there is time or a question

- The base, the five-layer digs and the blocks are not in the demo. One line: "Underground the signal dies, so you program the rover with blocks before it goes. That is the second answer to the theme."
- Show the dev panel (key left of 1) only if asked how the delay works: it changes it live.

## Judging criteria

| Criterion | Weight | Our case | Show it with |
|---|---|---|---|
| Concept | 30% | "Out of Sync" is the rule of play, not the setting: every order arrives late, so you act on a future you have to predict. Each mission asks it differently: steer early, cut early, drive early, aim where it will be, program before the signal dies. | Queue and crosshair; the nine-second missile; IN SYNC as the release |
| Execution | 50% | A full arc beyond the demo (launch to final boss), several mission types on one delay engine, save slots, base building, a block language, voiced lines, graphics levels, headless self-play. | The demo itself; one sentence each for the dig and the base |
| Presentation | 20% | One sentence of premise, a rule the judges feel in the first 20 seconds, a cliffhanger, a final payoff and a closing line. | The talk track, under 3:00 |

## Technical depth (checked against the code)

1. **One delay engine.** `autoload/Link.gd` queues orders, telemetry and radio; launch, landing, run, chase, dig and The Silence all use it. A blackout stops link time, so everything in flight waits.
2. **Several speeds of light.** Each order has a delay mode (link, relay, Earth, tachyon or none). Orders of one mode arrive in the order sent; a faster mode overtakes a slower one (`Link.send`, `Link.transit_time`).
3. **One program interpreter, three users.** The live dig, the dry run that previews a program (`missions/dig/DigDryRun.gd`) and background digging (`missions/dig/AutoDig.gd`) run the same `blocks/Interpreter.gd`.
4. **The game plays itself.** `--demo --autoplay --soak` and `--full --autoplay --soak` run headless; a test holds the demo to its time limit. There are 170+ test files.
5. **Reproducible voice.** Lines are recorded on this machine by a script (`tools/voice.sh`, Kokoro), keyed by line id, so an edited line is re-recorded rather than left wrong.
