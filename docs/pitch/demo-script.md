# Last Signal: the 3-minute live demo

Theme: **Out of Sync**. Checked against `main` at `92907d8`.

> **Before you present: the ending is not on `main` yet.** CB-004 ends the demo with the chase and a cliffhanger. The cliffhanger cutscene is merged (#165) but nothing in the flow plays it yet, and the chase is still being built. Today `--demo` ends with a deep dig. Use [Ending A](#ending-a-chase-and-cliffhanger) once the chase is merged, both are in the flow and you have played them; until then use [Ending B](#ending-b-deep-dig-what-main-does-today).

## Start

```sh
tools/godot.sh --path . --fullscreen -- --demo
```

Sound on. Run it once before you go on stage: the first launch after an update imports for a few seconds. Check the delay multiplier is ×1.0 (open the dev panel with `§` or `` ` ``).

**Time.** `--autoplay` takes 190 s from New Game to the end card with the dig ending, and a person reads, waits and misses. To stay near 3 minutes, make the skips marked ⏩. With the chase in place of the dig the run is estimated at about 3:15 before skips.

## Beats

Times are a guide, measured from the autoplay run.

| Time | On screen | Press | Say | If it fails |
|---|---|---|---|---|
| 0:00 | Splash: Earth at night, NEW GAME selected | **Space** | "You are mission control on Earth. Your orders take time to reach Mars." | Click NEW GAME. |
| 0:05 | Pad at dawn, countdown | **Hold Space** until liftoff | "On the pad the delay is zero. What I press happens now." | The count holds at T−3 until you hold Space. If you let go early it recycles: hold again. |
| 0:12 | Liftoff and ascent | ⏩ **Enter** | "Off we go." | Enter only skips the ascent. |
| 0:16 | Orbit, trans-Mars injection gauge | **Hold Space**, release in the green | "One burn to Mars." | Short: hold again. Long: carry on, it cannot fail. |
| 0:24 | Asteroid field. A pause explains the delay readout | **Space** to continue, then **W A S D** | "That number is the delay. I steer for where the ship will be, not where it is." | 3 hits restart from a checkpoint. Running long: **Shift+Enter**. |
| 0:55 | Mars approach, periapsis figure | Hold **S**, let go as it nears 360 km | "Even the trim lags, so I let go early." | Cannot fail: the computer finishes the correction. |
| 1:08 | Card LAUNCH COMPLETE | ⏩ **Space** twice | (nothing) | It continues by itself. |
| 1:12 | Entry, then "prepare for landing" | ⏩ **Enter** | "A dust storm. The autopilot is blind, so I land by hand." | |
| 1:18 | Nose camera, altitude and speed gauges | **W A S D** tilt, **Space / Shift** throttle, **E** cut engines | "Under a second of delay is enough to make landing hard." | A crash restarts the descent. After a second crash, **Shift+Enter**. |
| 1:35 | Mars globe | Click the **Deep Canyon** pin, **Space** | "This is home base." | **Shift+Enter** launches Deep Canyon. |
| 1:39 | Loadout | **Space** | "Anything not banked is lost with the rover." | **Shift+Enter**. |
| 1:42 | Surface run, about 40 s | **A / D** lane, **W / S** speed, **Space** jump | "Each cyan marker is a command still on its way, drawn where it will take effect." | If you send nothing, `--demo` still banks at the first pad and calls the rover home. A destroyed rover ends the run and the flow goes on. |
| 2:20 | Results: sieving breakdown | **Space** (skip), **Space** (continue) | "Only banked cargo, plus what the return saves, comes home." | **Shift+Enter**. |

## Ending A: chase and cliffhanger

**Not on `main`.** This follows CB-004. The strike keys come from unmerged work: confirm them, and every time here, after the merge.

| Time | On screen | Press | Say | If it fails |
|---|---|---|---|---|
| 2:26 | The run again. Something follows the rover | **A / D**, **Space** jump | "Something is following us, and the rover has no weapons." | |
| 2:32 | Houston readies a missile from Earth | **1 / 2 / 3**: mark a lane (expected keys) | "The missile takes about six seconds. I mark where the thing *will* be, and get out of the way." | A miss leaves two missiles. Drive in the marked lane so it follows you, then leave late. |
| | Marker counting down, launch inset | change lane before it lands | "Lead it into the mark, then leave." | Being caught does not end the run before the last missile lands. |
| | After the first hit, fake copies (cut first if time ran short in the build) | mark the real one | "Now it is faking our telemetry." | If there are no copies, skip this line. |
| 3:00 | Cliffhanger, 14 s: the wreck, then the ridge, then TO BE CONTINUED | nothing (**Space skips it**: stop pressing jump) | "There are more of them, and they have the Solkin. That is the next chapter." | To show it on its own: `tools/godot.sh --path . res://cutscenes/CliffhangerDemo.tscn`. |
| 3:15 | End card | **Space** | "Every order arrived late. That is Out of Sync." | |

If the chase stalls, press **Shift+Enter** and tell the ending aloud: "It catches us or we catch it, and then we find there are more."

## Ending B: deep dig (what `main` does today)

| Time | On screen | Press | Say | If it fails |
|---|---|---|---|---|
| 2:26 | Globe again | Click Deep Canyon, **G** | "The run found a deposit underground." | **Shift+Enter** picks the dig. |
| 2:30 | Loadout | **Space** | (nothing) | |
| 2:32 | Side-on dig, block editor, program already loaded | Click **UPLOAD** | "Five seconds each way. Below eighty metres it cannot hear us, so I send a program." | If Upload is missed, click it again. **Shift+Enter** skips. |
| 2:40 | Bot digs below the RADIO SHADOW line; an echo probe is used | nothing | "It is on its own. We only see what its sonar last sent." | The map is titled Ash Ridge: `--demo` always uses that map. |
| 3:05 | Results, then the end card | **Space** | "Every order arrived late. That is Out of Sync." | |

## Keys for when things go wrong

| Key | Does |
|---|---|
| **Shift+Enter** or **F1** | Skips the current mission or screen. The main recovery key. |
| **Enter** (no Shift) | Skips only the ascent and entry cutscenes. |
| `§` or `` ` `` | Dev panel: delay, camera, skip, refill hull, blackout, glitch. |
| **−** / **=** | Delay multiplier down or up by 0.1. It stays until changed, so set it back to ×1.0. |
| **Esc** | Settings menu (graphics, frame rate, volume). On the globe with a briefing open, it closes the briefing first. |
| F5 | Ghost of the true position. |
| F9 | Video delay 0 → 0.5 → 2.0 s. It starts at 0 (live video). |

Avoid on stage: **F2 / F3** during the run, and F4 unless you mean to cut the link.

## If the game dies

- Relaunch at the step you were on: `tools/godot.sh --path . --fullscreen -- --demo --mission=landing` (also `launch`, `run`, `dig`), or `--step=globe`.
- Nothing works by hand: `tools/godot.sh --path . --fullscreen -- --demo --autoplay` plays the whole flow by itself while you talk.
