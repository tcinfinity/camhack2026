# Last Signal: 3-minute demo script

**Start (MacBook, 16:10):** `tools/godot.sh --path . --fullscreen -- --demo`, sound on.
**Backup:** add `--autoplay`, and the whole run (splash → Launch → globe → Run → Mining) plays itself in about 2 min 10 s while you talk over it.

**On a 16:10 screen** (1512×982, 1440×900) the 16:9 feed has thin dark bars top and bottom. That is intended: pixels stay square, brackets stay on target, and the HUD uses the full screen. Mirroring to a 16:9 projector at 1920×1080 removes the bars. Do one dry run on the laptop itself: the first launch after an update re-imports for a few seconds.

| Time | Screen | You press | You say (roughly) |
|---|---|---|---|
| 0:00 | **Splash** (Earth at night) | **SPACE** (New Game is selected) | "You're mission control on Earth, driving a rover on Mars. Every command takes time to get there, and every picture you get back is already old. You see the past and control the future." |
| 0:15 | **Launch**: pad | hold **SPACE**, release in the **green** band | "Delay is zero on the pad. Watch the line at the top left: green dots are my commands going up, red dots are telemetry coming down." |
| | Asteroid field | **WASD** steer | "Now the delay climbs to 0.6 seconds. The dashed box is where the rocket *really* is: a tutorial aid… and it just switched off." |
| 0:45 | Card | SPACE | "Next stop Mars: two seconds each way." |
| 0:48 | **Globe** (hologram of Mars) | click the cyan **Deep Canyon** pin (centre), then **SPACE** (or LAUNCH on the briefing) | "Four mining sites. The safe ones are locked; we're going to Deep Canyon: danger four, rare ore, rockfalls… and something called Echo sightings." |
| 0:50 | **Run to the Mine** (camera Mk I, the grainy PS1 feed) | **A/D** lane, **W/S** speed, **SPACE** jump | "The rover on screen is two seconds old, and my command lands two seconds from now, so it takes effect *twice* the delay ahead, at the chevrons on the road. I steer at the chevrons, not the rover." |
| | about 15 s in (170 m): `CAMERA UPGRADE · MK II` and Houston's "Mark Two" line | nothing, it upgrades itself | "Houston just patched the camera firmware: Mark Two." |
| | right after that, on the straight | **F8** ×2 (Mk III, Mk IV), wait 3 s, **F8** ×2 (back to Mk I, then Mk II) | "Same scene, better camera: Mk III, Mk IV… and this is where we started." See *Camera tiers* below. |
| | Volcano eruption banner, LAVA BOMB · LANE n | change lane early | "The bombs are tracked live from orbit. My rover isn't." |
| | Falling rock (red ellipse, IMPACT · LANE n) | **S** to slow down | "I slow down now and let it land in front of me." |
| | Dust storm | keep steering at the chevrons | "Visibility down. Trust the markers, not the picture." |
| | *(optional)* | **F9**, then F9 until `DOWNLINK ×1.0` | "What if the video were live and only my commands were late?… Still hard." |
| 1:35 | Card | SPACE | "Strange tracks beside the road… not ours." |
| 1:40 | **Mining 4c** (camera Mk II, top-down board, block editor on the right) | the three drags below, then **UPLOAD** | "Five seconds each way. You don't drive this, you program it. And a solar conjunction is coming: the Sun will cut the link." |
| | `SOLAR CONJUNCTION IN …` banner; a `QUAKE` area appears on the board | nothing | "Mars warns us at least twelve seconds ahead, more than a round trip. I could send ABORT or RETREAT, but this program already looks before it moves." |
| | **Loss of signal** (frozen grey frame, Sun on the signal line, age counting up) | nothing (that's the point) | "Whatever program is on board keeps running. I find out what happened when the signal comes back." |
| | Link restored (a PACKET LOSS hiccup) | | "A rockfall… right in the rover's path. *Placed*, not fallen. Only a program that looks before it moves survives." |
| 2:45 | Mining card, end card | SPACE | "Every picture you saw was already old." SPACE on the end card goes back to the splash. **Load Game** there opens the globe, with Deep Canyon glowing amber, **EXPLORED** (the game autosaves). |

## Mining 4c: three drags

The editor opens with the starter, `REPEAT UNTIL ore here → FORWARD 1`, then `DRILL`. A blind FORWARD crashes into the rockfall.

1. Drag **IF** from the palette into the REPEAT UNTIL body, above FORWARD. It already reads `rock ahead`.
2. Drag **TURN LEFT** from the palette into the IF's **THEN** slot.
3. Drag the existing **FORWARD 1** into the IF's **ELSE** slot.

Then press **UPLOAD**. The chip `Upload · PRG-01` shows its transit time (about 5.4 s), and uploading starts the conjunction countdown.

**ABORT / RETREAT** (the INTERRUPT row above UPLOAD) are priority commands that still take the 5 s delay: ABORT stops the rover where it is, and RETREAT drives it back to base. Mention them at the QUAKE warning, but **don't press them in the demo**: either one stops the program before it reaches the ore.

## Camera tiers (F8)

F8 cycles the rover's camera **Mk I → II → III → IV → I**. The badge under the clocks shows the tier (`CAM MK II  400×225 · 15-BIT`) and a notification names it.

| Tier | Looks like |
|---|---|
| Mk I | 320×180, strong dither, flat light (where Launch and Run start) |
| Mk II | 400×225, light dither, low sun with long shadows, haze (Run after 170 m, Mining) |
| Mk III | 800×450, smooth, full colour, faint grain |
| Mk IV | native resolution: sharp, sun with a blue halo, moon top right |

- **Show it in Run, right after the automatic Mk II upgrade** (about 15 s in). Pressing F8 before that steals the moment: if the camera is already Mk II or better at 170 m, the upgrade notification and Houston's "Mark Two" line don't happen. Run never lowers a tier you picked.
- Four presses bring you back to where you were. Each mission sets its own tier on entering, so Mining always starts at Mk II.
- **If Mk IV stutters on the laptop**, press F8 twice to get back to Mk II.

## Don't press

| When | Don't | Why |
|---|---|---|
| Run | **F2 / F3** (delay ∓0.5 s) | Run's delay ramps 1.5 → 2.5 s, and its hazards and chevrons are timed for that ramp. Use F2/F3 in Launch or Mining only. To make Run easier or harder, use **− / =** (the multiplier scales the whole ramp, and the chevrons follow). |
| Before the demo | leaving the delay multiplier off ×1.0 | It stays across missions and checkpoint restarts (only quitting the game resets it). Open the dev panel (§) and check `DELAY ×` reads 1.00. |
| Run, before 170 m | F8 | It skips the automatic "Mark Two" upgrade beat (notification and radio line). |
| Mining, after UPLOAD | **W / A / D / SPACE** | Those are live drive commands. When they arrive they go ahead of the program and push the rover off its path. |
| Mining 4c | **ABORT / RETREAT** | Either one stops the program before it reaches the ore. |
| Anywhere | F9 left below ×1.0 | The chevrons assume the normal delay. Press F9 until `DOWNLINK ×1.0`. |
| Globe | drag-rotating forever | The idle spin is fine. Click Deep Canyon and go. |

## Recovery keys

**On the MacBook (no Fn row):** the key left of 1 (`§` on a UK keyboard, `` ` `` on US) opens the **dev panel**, with the same actions as buttons. **−** and **=** make the delay shorter or longer (×0.1 steps, shown on screen; it stays across missions, so press = back to ×1.0 before the demo). **Shift+Enter** = F1.

| Key | Use it when |
|---|---|
| **F1** / **Shift+Enter** | Anything is stuck or running long: it skips the current mission or screen. On the globe it launches Deep Canyon. The end card shows SKIPPED for a skipped mission. |
| **F4** | Mining has not gone dark yet and you want the blackout now. |
| F5 | Toggle the true-position ghost: "the past" in one picture. |
| F6 | Force a stream glitch (`PACKET LOSS · FRAME … REBUILT`). |
| F7 | Spawn a falling rock in Run. |
| F8 / F9 | Camera tier / telemetry delay, as above (also buttons in the dev panel). |
| **−** / **=** | Too hard for this audience? Shorten the delay (×0.8 still shows the idea). Too easy? Lengthen it. |

## If something goes wrong

- **Crashed or lost in a hazard:** keep talking. Launch and Run restart from a checkpoint by themselves after the hull-breach banner. That's the point: the delay is hard.
- **Running over time:** F1 on the current mission. Don't fight it on stage.
- **Mining program wrong:** fix it and UPLOAD again before the blackout. If it's already dark, let it crash, say "that's what a blind program does", then F1.
- **The game freezes or closes:** relaunch straight into the mission you were on: `tools/godot.sh --path . --fullscreen -- --demo --mission=run` (or `launch` / `mining`).
- **Nothing works:** `tools/godot.sh --path . --fullscreen -- --demo --autoplay`, and narrate over the attract run: same game, played by a bot, done in about 2 minutes.
