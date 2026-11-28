# Last Signal: 3-minute demo script

**Start (MacBook, 16:10):** `tools/godot.sh --path . --fullscreen -- --demo`, sound on. **Backup:** add `--autoplay` and the whole run plays itself in about 2 minutes, so you can just talk over it.

**On a 16:10 screen** (e.g. 1512×982 or 1440×900) the 16:9 feed has thin dark bars top and bottom. That is intended: pixels stay square and the brackets stay on target, and the HUD still uses the full screen. When mirroring to a 16:9 projector, set the Mac display to 1920×1080 and the bars go away. Do one dry run on the actual laptop: the first launch after an update re-imports for a few seconds.

| Time | Screen | You press | You say (roughly) |
|---|---|---|---|
| 0:00 | Title | SPACE | "You're mission control on Earth, driving a rover on Mars. Every command takes time to get there, and every picture you get back is already old. You see the past and control the future." |
| 0:10 | Intro card | (wait 2 s) | |
| 0:12 | **Launch** | Hold **SPACE**, release in the **green** band | "Delay is zero on the pad. Watch the strip at the top: green dots are my commands going up, red dots are telemetry coming down." |
| | Climb and asteroid field | **WASD** steer | "Now the delay climbs to 0.6 seconds. The dashed outline is where the rocket *really* is. That's a tutorial aid… and it just switched off." |
| 0:40 | Card | SPACE | "Next stop Mars: two seconds each way." |
| 0:45 | **Run to the Mine** | **A/D** lane, **W/S** speed, **SPACE** jump | "The rover on screen is two seconds old, and my command lands two seconds from now. So it takes effect *twice* the delay ahead, at the chevrons on the road. I steer at the chevrons, not at the rover." |
| | Falling rock (red ellipse, IMPACT · LANE n) | **S** to slow down | "Earth tracks the rock live, but my rover is two seconds late. I slow down now and let it land in front of me." |
| | Lava crack | **SPACE** early | Jump when the chevron reaches it, not the rover. |
| | *(optional)* | **F9** once or twice | "What if the video were live and only my commands were late? …Still hard. Back to real." Press F9 until the note reads `DOWNLINK ×1.0`. The road chevrons are not adjusted below ×1.0, so dodge by eye while it is on. |
| 1:30 | Card | SPACE | "Strange tracks beside the road… not ours." |
| 1:35 | **Mining 4c** | the three drags below, then **UPLOAD** | "Five seconds each way. You don't drive this, you program it. And a solar conjunction is coming: the Sun will cut the link entirely." |
| | Blackout (grey frozen feed, Sun on the strip) | nothing (that's the point) | "Loss of signal. Whatever program is on board keeps running. I find out what happened when the signal comes back." |
| | Link restored | | "A rockfall… right in the rover's path. The radio says it was *placed*, not fallen. Only a program that looks before it moves survives." |
| 2:40 | Card, end card | SPACE | "Every picture you saw was already old." |

## Mining 4c: three drags

The editor opens with the starter: `REPEAT UNTIL ore here → FORWARD 1`, then `DRILL`. A blind FORWARD crashes into the rockfall.

1. Drag **IF** from the palette into the REPEAT UNTIL body, above FORWARD. It already reads `rock ahead`.
2. Drag **TURN LEFT** from the palette into the IF's **THEN** slot.
3. Drag the existing **FORWARD 1** into the IF's **ELSE** slot.

Then press **UPLOAD** (the chip shows `UPLOAD · PRG-01` with its transit time). Uploading starts the conjunction countdown.

## Recovery keys

| Key | Use it when |
|---|---|
| **F1** | Anything is stuck or running long: skips the mission (or card). The end card shows SKIPPED. |
| **F4** | Mining has not gone dark yet and you want the blackout now. |
| F2 / F3 | Delay −/+ 0.5 s, to show how much harder it gets. **Not during Run:** Run's delay ramps 1.5 → 2.5 s and its hazards and road markers are timed for that ramp. Use F2/F3 in Launch or Mining only. |
| F5 | Toggle the true-position ghost (explains "the past" in one picture). |
| F6 | Force a stream glitch (PACKET LOSS tag). |
| F7 | Spawn a falling rock in Run. |
| F8 | Cycle the camera tier Mk I → IV (changes the feed quality). |
| F9 | Telemetry delay ×1.0 → ×0.5 → ×0.0 (live video, commands still late). A notification shows the setting. Always leave it on **×1.0**; the next mission resets it anyway. |

## If something goes wrong

- **Crashed or lost in a hazard:** keep talking. Launch and Run restart from a checkpoint by themselves after the hull breach banner. That's the point: the delay is hard.
- **Running over time:** press F1 on the current mission. Don't fight it on stage.
- **Mining program wrong:** fix it and UPLOAD again before the blackout. If it's already dark, let it crash and say "that's what a blind program does", then F1.
- **The game freezes or closes:** relaunch straight into the mission you were on: `tools/godot.sh --path . --fullscreen -- --demo --mission=run` (or `launch` / `mining`).
- **Nothing works:** run `tools/godot.sh --path . --fullscreen -- --demo --autoplay` and narrate over the attract run. It's the same game, played by a bot, and it finishes in about 2 minutes.
