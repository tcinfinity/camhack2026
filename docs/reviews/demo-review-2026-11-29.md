> Copy of the lead's compiled review, taken 2026-11-29. It judges `cb9ec26`; much of it has since been acted on (#300, #303, #317).

# Demo review, compiled 2026-11-29 ~13:00

Three parts: Fable 5.2's read (the lead, written after the two reviews), then the two worker reviews in full.
Build reviewed: main `cb9ec26`, `--demo --autoplay`, judged against the hackathon criteria
(Concept 30%, Execution 50%, Presentation 20%; theme "Out of Sync"; 3 minutes max).
Neither reviewer listened to the audio or watched motion; both judged from frames every ~10 s and the text.

## Part 1. Fable 5.2's read

**Scores as they stand** (the two reviews agree closely): Concept 7, Execution 6.5 to 7, Presentation 4 to 5.
Weighted, about 6.3 out of 10. The cheapest points are in Presentation and in the visible errors.

**The one thing that matters most: the demo is 3 min 58 s and the slot is 3 minutes max.** Our soak limit of 240 s
was set to CB-004's "about 3.5 minutes", which is over the rule. The antagonist appears at about 3:20 and the
cliffhanger at about 3:45, so in a timed slot the judges never see the ending. Everything else is secondary to this.

**Where both reviews agree, and I agree** (do these, in this order):
1. Cut the admin middle from `--demo`: the after-launch card, globe, loadout and both results screens, and shorten the
   base arrival. About 38 s for almost no risk, and none of it shows the theme.
2. Shorten the opening: 86 s pass before Mars and the delay reads 0.0 s for the first 30 s. Trim the ascent, the
   asteroid field and the Mars periapsis trim (about 35 to 45 s). Target a soak of 165 to 170 s so a human has margin.
3. Fix the text that contradicts the game: the results page says "The rover got away" after a direct hit; the
   after-launch card says "Delay: 2 seconds" while the HUD then shows 0.8 to 1.0 s; the end card is a stats table
   with "RUN TO THE MINE", "ORE 0" and a wall clock that advertises the overrun.
4. Make the delay visible: the EARTH and SIGNAL clocks are identical because the feed is live. Show "sent" and
   "arrives +1.0 s" instead, and make the uplink queue larger in the demo. This is the best value per line of code.
5. The cliffhanger names the Solkin, whom the demo never introduces. Change the line to "they've taken someone".

**Where I differ or add:**
- The tagline "You see the past. You control the future." is no longer true now the feed is live. Reviewer 1 is
  right, but it is Timothy's line and the game's identity: his call. "Every order arrives late" is accurate.
- Reviewer 1 would halve the surface run. I would keep the run at about 30 s: it is the only place the judge sees
  the rule applied on the ground before the chase raises the stakes.
- Do not spend time on chase art (reviewer 2, problem 3) beyond contrast on the Echo and one instruction at a time.
  The 9-second missile is the moment judges will remember; it must be readable, not prettier.
- Rehearse the missile call. The rendered autoplay and the headless soak ended the chase differently, so the best
  moment can miss live. The presenter needs a line for both outcomes.
- The deep dig is the second, cleverest answer to the theme (you program the rover because no order reaches it)
  and is not in the demo. Say it in one sentence in the talk track; do not add it to the demo.
- Reviewer 1's talk track is usable as written once the cuts land. Confirm the "one delayed link" claim (it is true:
  `autoload/Link.gd`, CONTRACTS section 1).

**Not verified by anyone:** audio and voice levels, motion, frame rate on an idle machine, a human playing the cut.

---

# demo-review-1: concept, theme, story, pacing, lines

Build: origin/main `cb9ec26` (does not include PR #293). One rendered `--demo --autoplay` run captured to 250 s, the cliffhanger and end card captured separately with `--step=cliffhanger`, and one headless soak for step times. Frames are `ls-x4/out/d-<seconds>.png` and `c-*.png`. I did not listen to the audio, so voice lines are judged as text. Teach lines that only show to a human player were read in `story/`, not seen.

**Length:** soak 237.7 s, before the end card. Steps: launch 86.2, card 6.4, landing 22.8, base arrival 15.4, globe 3.8, loadout 2.5, run 39.3, results 6.2, chase 37.1, results 4.1, cliffhanger 13.8. You are about 60 s over.

## Scores

| Criterion | Score | Why |
|---|---|---|
| Concept (30%) | 7/10 | "Your orders arrive late, so drive where things will be" is a strong, playable reading of Out of Sync, and the 9 s missile is excellent. It gets diluted by a base builder, a resource economy and an alien war. |
| Execution (50%) | 7/10 | Launch, HUD command queue and chase look like real work. The cliffhanger ridge (boxes), the sieving yard (blank domes) and overlapping captions look unfinished. Detail is demo-review-2's job. |
| Presentation / story (20%) | 4/10 | The theme is invisible for about 40 s, the stakes arrive at about 3:30, the ending names a race the demo never introduced, and it does not fit the slot. |

## Five biggest problems, in order

### 1. The theme is not there in the first 30 seconds (d-001 to d-050)
- d-008 to d-030: the HUD says **0.0s SIGNAL DELAY** the whole time and Space acts at once. A judge sees a rocket-launch game.
- d-040, d-050: 0.3 s then 0.6 s, crosshair white, status "IDLE". Nothing on screen looks late.
- d-060 is the first frame where a judge can see it (yellow crosshair away from the ship, queue of commands counting down). That is a third of your slot gone.
- **Fix:** (a) `--demo` skips the ascent and starts the field almost at once (`EARTH_BEATS_DEMO` and the other `EARTH_*_DEMO_S` in `autoload/Tuning.gd`, or drop the ascent in `missions/launch/`), saves about 20 s. (b) Start the demo field at 1.0 s delay instead of ramping (`LAUNCH_RAMP_DEMO_S`), saves 0 s. (c) One large line over the first steer: "YOU ARE ON EARTH. YOUR ORDERS TAKE 1 SECOND." Costs 0 s if it does not pause.

### 2. The game contradicts itself about the delay
- Tagline (d-001): "**You see the past.** You control the future." The README says the video is live and only commands are delayed. The EARTH and SIGNAL clocks (top left, every frame) read the same or 0.1 s apart. A judge who believes the tagline looks for lag in the picture and finds none.
- Card at d-100: "Delay: **2 seconds**." The HUD then reads 0.8 s (landing), 1.0 s (run), 0.8 s (chase). The number goes **down** as you get to Mars, after Houston said it grows with distance.
- **Fix:** tagline to "Every order arrives late." (`story/titles.json`). Delete the "Delay: 2 seconds" line (`story/cards.json`), or cut the card. Hide the twin clocks in `--demo`, or make the second one "ORDER ARRIVES AT" (`hud/`). Costs 0 s.

### 3. The ending pays off a story that was never set up (cliffhanger, c-006)
- "There are more of them, and they've got **Solkin**." `first_solkin` is not in `Main.STEPS`. The judge has never heard the word.
- "**More** of them": the demo never calls the chaser an Echo aloud. The HUD tag says ECHO, Houston says "something".
- The run sets up "Find what is under the ridge" and nothing is found.
- Right after the chase: a bright yard, "Back safe", and "No idea. An old sentry?" (d-250). The tension dies just before the reveal.
- Two caption streams at once (narrator text under the letterbox, Houston above it).
- **Fix:** change the line to "Look up on the ridge. There are more of them, and they've taken someone." or name the Solkin with one line during the run (`story/cutscenes/cliffhanger*.json`, `story/radio.json`). Cut `results:chase` from `--demo` (`Main.gd`), saves 4.1 s. Drop the narrator subtitles in the demo cliffhanger. Best of all, end on "Your orders arrive late. So did ours." over the ridge, not on a "Mission time" table.
- The end card's text is good ("Every order you gave arrived late"). Its table still says "RUN TO THE MINE" and there is no mine in the demo (`Strings.MISSION_NAMES`).

### 4. A 30 s hole of admin in the middle (d-100 to d-150, d-200)
Text card 6.4 s, base tour 15.4 s ("Building takes materials..."), globe 3.8 s (d-150: six resources all zero, three locked sites), loadout 2.5 s, sieving 6.2 s ("10.0 per 10 sieved"). None of it is about being out of sync and none of it is used later in the demo.
- **Fix:** `--demo` goes landing → run → chase → cliffhanger (`Main.gd` `STEPS` / `_next`). **Saves 34.3 s**, plus 4.1 s for `results:chase`. Update `tests/test_demo_soak.gd` expectations if it asserts steps.

### 5. Instructions are paragraphs, and they collide with the action
- d-110: a 40-word teach paragraph over a dimmed screen ("Hold the W A S D key on the warning until the dot's back in the ring..."), with a second Houston line still showing underneath.
- d-160: two Houston quotes on screen at once, both over the rover.
- d-220: banner, objective, side note, subtitle and key list all say different things about the missile.
- **Fix:** one short line at a time in `--demo` (`story/teach*.json`, `story/teach/`): "Gust coming. Hold the key on the warning." and "Orders are late. Drive early." Hold radio while a teach card is up (`hud/`). Saves a few seconds of reading.

Also check: in my rendered autoplay the chase ended "The rover got away" (d-250) although the headless soak ended `reason: destroyed`. The second interceptor, the demo's best moment, can miss. Rehearse it.

## What to cut to reach 3 minutes

| Cut | Saves (s) |
|---|---|
| Card, base arrival, globe, loadout, both results screens | 38.4 |
| Ascent cutscene (estimate) | ~20 |
| Mars periapsis trim and orbit burn in `--demo` (`ARRIVAL_*_DEMO_S`; it teaches jargon, not delay) (estimate) | ~17 |
| Run half as long (`RUN_LENGTH_DEMO_M` 480 → 240; the chase shows driving again) (estimate) | ~18 |
| **Total** | **~93, giving about 2:25** |

That leaves room for the end card and for the presenter's own reaction time. Keep landing, chase and cliffhanger.

**If there is no time to change code:** press Enter to skip the ascent, and Shift+Enter (or F1) on the card, base tour, globe, loadout and both results screens. Estimated finish 3:00 to 3:10, which is too tight; also skip the Mars trim only if you have rehearsed what Shift+Enter does there (it skips the whole mission it is in).

## What a judge will remember
1. Calling a missile that takes 9 seconds and steering the monster into the spot.
2. The yellow crosshair running ahead of the ship, if you point at it.
3. The launch looked good.

They will not remember the base, the ores, the sites or the word "periapsis". They may remember being confused about who the green one was.

## Talk track (3:00, for the cut build above)

Timestamps are targets, not measured; rehearse twice with a clock. Stop talking when Houston says something that matters ("nine seconds", "get out of that lane").

| Time | On screen | Presenter says |
|---|---|---|
| 0:00 | Splash | "This is Last Signal. You're mission control on Earth. Your spacecraft is millions of kilometres away, so every order you give arrives late. You and your ship are out of sync, and that's the whole game." |
| 0:12 | Asteroid field | "I press left now. Watch the ship: nothing. There it goes, a second later." |
| 0:22 | Queue and crosshair | "These are my orders still in flight. The yellow crosshair is where the ship will end up. I'm not steering the ship I see, I'm steering the one that exists a second from now." |
| 0:40 | Targeting lost | "Now we take the crosshair away, and you have to hold that future in your head." |
| 0:55 | Landing | "Mars. Dust storm, autopilot gone. I have to cut the engines *before* I touch down, because the order needs time to get there." |
| 1:20 | Run | "Same rule on the ground. See a rock and react, and you've already hit it. You drive early." |
| 1:40 | Something on the track | "Something is waiting for us." (Then be quiet.) |
| 1:55 | Missile call | "We have no weapons. Earth can send one, but it takes nine seconds. So I don't aim at where it is. I aim at where it will be, and I use myself as bait." |
| 2:10 | Countdown | "Lead it into the lane... and get out." (Quiet for the impact.) |
| 2:30 | Ridge | (Silent. Let the line land.) |
| 2:40 | To be continued | "Under the hood: every command goes through one delayed link, so the ship, the HUD queue and the weapons all share the same lateness. Built in Godot. There's a base, deep digs you program with blocks because you lose signal underground, and a final boss." |
| 2:55 | End card | "Last Signal. Every order arrives late. Thank you." |

The "one delayed link" claim comes from the project docs; I did not audit the code, so confirm it before saying it. Mention the block-programmed dig: it is the cleverest second answer to the theme and the demo never shows it.

---

# demo-review-2: execution (2026-11-29, ~12:50)

Watched: `--demo --autoplay` on origin/main cb9ec26 (includes the graphics settings commit), 30 frames from
one run, frames in `ls-x6/out/review2/d-<seconds>.png` (times are seconds of wall clock from start).
DEMO total: **game 237.6 s, wall 256.1 s** on a heavily loaded machine (load 40–100). Not watched: audio,
motion between frames, a human playing. Frame-time figures from this run are not trustworthy.

## Scores

| Criterion | Score | Why |
|---|---|---|
| Concept 30% | **7/10** | Command latency that grows with distance is a real, honest take on "Out of Sync". The uplink queue and the predicted crosshair show it well. On screen it is often only small text. |
| Execution 50% | **6.5/10** | Launch, staging, orbit, asteroid field and base look strong, and there is real systems depth. It drops sharply from landing onwards: flat placeholder geometry, a confusing chase, a stiff final shot, two visible text/logic errors. |
| Presentation 20% | **5/10** | Too long by a minute. 86 s is spent before Mars. The antagonist arrives around 200 s, after the 3-minute cut-off, so in a live slot judges would never see the twist. |

What is good: 6–35 s (pad, liftoff, separation, TMI) looks finished. 55–75 s (queue of "Steer left" with
countdowns, yellow/green reticle) is the best theme evidence in the game. Camera resolution falling with
distance (NATIVE → 512×288 → Mk I 320×180) is a clever idea.

## Five biggest problems, in order

### 1. 4 minutes for a 3-minute slot; the payoff is last (all; chase starts ~200 s, cliffhanger 255 s)
Measured: launch 86.2, card 6.4, landing 22.8, arrival 15.4, globe+loadout 6.2, run 39.2, results 6.2,
chase 37.1, results 4.1, cliffhanger 13.8 = 237.4 s plus splash and end card.
Fix: the cut list below. Saves ~65 s.

### 2. The pictures do not prove "out of sync" (every HUD frame, e.g. 6, 45, 185, 235 s)
`EARTH 12:46:02.3 / SIGNAL 12:46:02.3` are identical next to "1.0s SIGNAL DELAY". `Tuning.FEED_DELAY` is 0
(the view is live, only commands are late), so `hud/LinkPanel.gd:104` prints two equal clocks and an
empty packet line. A judge reads this as "the delay does nothing". The real evidence (queue, SENT strip)
is ~14 px text in the bottom-left corner.
Fix: when `FEED_DELAY == 0`, relabel the pair as `SENT hh:mm:ss.s / ARRIVES +1.0 s` (second clock =
now + Link.delay), or hide the clocks. Make the uplink queue about 1.5× larger in `--demo`
(`hud/UplinkQueue.gd`, `hud/PacketStrip.gd`). 0 s change. Highest value per line of code here.

### 3. The chase is hard to read and looks unfinished (205–235 s)
- Echo is a ~70 px black silhouette on dark red ground; rover is ~60 px. No contrast.
- Fake copies (235 s) are flat white blocky cut-outs that look like missing textures, not decoys.
- 215 s: full-screen dim with a two-line paragraph; the prompt behind it is unreadable and says "IN 0 s".
- Three instructions say overlapping things at once (banner, top-right objective, bottom-left hint).
- Strikes are not visible in any sampled frame (sampling every 10 s may have missed them).
Fix: `missions/chase/ChaseView.gd`/`ChaseEncounterView.gd`: camera closer, red rim light/emissive eyes on
the Echo; `bosses/Ghost.gd` + `mk1_ghost.gdshader`: copies as translucent glitching versions of the Echo
model; keep only the centre banner; shorten `chase_teach` to "Press 1, 2, 3: missile on that lane. Nine
seconds." or skip the pause in `--demo` (saves ~5 s).

### 4. Wrong or contradictory text that judges will read (245 s, 265 s)
- 245 s: after a **direct hit** (result `reason: destroyed`) the results screen says "Back safe / The
  rover got away" (`scenes/Results.gd:182` ignores the reason). The next shot says the wreck is not
  moving. Fix: "Echo destroyed" when `reason == "destroyed"`.
- 265 s end card is a debug table: "MISSION TIME 2:56" beside "WALL CLOCK 4:16" (advertises going over
  time), "RUN TO THE MINE" (no mine in the demo), "ORE CARRIED 0", "ORE 0". Fix: `Main.gd:455-464`, in
  `--demo` show only title + the two closing lines (they are good) at larger size. Saves ~3 s.
- 195 s results: "+0 IRON · 10.0 per 10 sieved" mid-count reads as broken. Cut the screen (below).

### 5. Placeholder-looking art at the moments that should impress (115–135 s, 185 s, 255 s)
- 255 s, the **last image**: four identical Echo models standing in A-pose on a cylinder, the Solkin a
  cyan stick mannequin, box rubble, large flat translucent blobs top-right that look like a render bug.
  Fix: `story/cutscenes/cliffhanger.json` + the actor code: vary yaw/scale/idle animation, crouch or
  advance, push the camera in to silhouettes against the sun, delete the smoke discs. (solkin-model worker
  fixes the mannequin; check this frame after their PR.)
- 125 s: the landing pad is two flat pale-cyan bars filling the screen; looks like a UI overlay error.
  Add texture/edge lights and dim it (`missions/landing/LandingWorld.gd`). Engine bells in all four
  corners with smeared glows also read as artefacts.
- 185 s: the mine entrance is a black pixel blob on a flat cardboard cliff, and the demo never goes in.
  Hide it in the demo run.

Smaller: 55/75 s ghost "0.0s" text overlaps the newest queue row (`hud/UplinkQueue.gd` exit animation;
very visible at the best theme moment, worth fixing). 105 s "DUST STORM" toast caught clipped at the right
edge (may be mid slide-in). 115 s tiny "arrow: drift…" text is unreadable on orange. 145 s globe: site
labels and resource icons are illegible on a projector, most sites "LOCKED". "PRESS ESC FOR SETTINGS" and
"HULL — — —" sit on every frame including cutscenes; hide the former in `--demo`. At 1600×900 most HUD
captions will be unreadable from the back of a room.
Check before demo: the timing log shows 1.5–2.5 s hitches in landing (+6 s), run (+4 s) and chase
(+12 s). Probably load from other agents, but run `--demo --autoplay` once on an idle machine and read the
DEMO lines.

## Cut to reach 3:00 (from ~4:00; target ≤ 2:50 game time to leave margin)

| Cut | Where | Saves |
|---|---|---|
| Launch: start at T-3, shorten ascent/staging/TMI | `missions/launch/` demo timings | ~12 s |
| Asteroid field shorter (35–80 s look the same) | `missions/launch/LaunchField.gd`/Tuning | ~12 s |
| Mars arrival periapsis trim: auto or drop | `MarsArrival.gd` | ~10 s |
| after_launch card | `Main.STEPS` in demo | 6 s |
| Base arrival 15.4 → 6 s | `story/cutscenes/base_arrival.json` demo variant | 9 s |
| Globe + loadout | `Main.STEPS` in demo | 6 s |
| results:run and results:chase | `Main.STEPS` in demo | 10 s |
| Surface run 39 → 28 s | demo run length | ~11 s |

Total ≈ 76 s → about 2:45. Keep the chase and cliffhanger whole. Alternative if code risk is too high:
the presenter presses F1 to skip card, arrival, globe, loadout and both results (~37 s, no code), which is
still not enough on its own. Re-run `tests/test_demo_soak.gd` after any cut.

## What a judge will remember

1. The rocket on the pad and the stage separation.
2. Pressing a key and watching it queue, then arrive late, while a rock closes in.
3. "Something has been watching the same delay" — if they are still there to see it.

Not the base, the globe, the sieving or the end-card stats.

## Technical depth worth saying out loud (judges cannot see it)

- One delay engine (`autoload/Link.gd`) drives everything: uplink/downlink queues, radio lateness,
  blackouts that freeze link time, delay ramps.
- The HUD's sent → received → confirmed states and the predicted reticle are derived from it.
- Camera fidelity degrades with distance (custom SubViewport + post shader).
- The whole game plays itself headless as a soak test; 157 `.gd` files under `tests/`.
- Every spoken line is generated by a reproducible TTS pipeline (Kokoro, `tools/voice.sh`).
- Show for 10 s if asked: F9 toggles telemetry delay live, F8 cycles camera tiers.
