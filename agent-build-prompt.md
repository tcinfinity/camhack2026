# Build prompt — "Last Signal" (CamHack 2026, theme: Out of Sync)

You are building a playable prototype of a game in **Godot 4 (latest stable 4.x) using GDScript only**. No C#.

You have no access to the design discussion, so everything you need is in this document. When something is unspecified, choose the simplest option that keeps the game fun and demo-able, and note the decision in `DECISIONS.md`.

---

## 1. The game in one paragraph

You are mission control on Earth, driving a rover on Mars. Every command you send takes time to arrive, and every picture you get back is already old: **you see the past, you control the future.** The signal delay grows the further you go, until you can't steer live and must program the rover instead. Along the way you discover Martians: the friendly **Solkin** and the hostile **Echoes**, who secretly sabotage the mission and fake your telemetry. (All names are working titles; keep them in one `Strings.gd` so they can be renamed.)

**Prototype scope (judged in a 3-minute live demo):**
1. **Launch** — tutorial with an asteroid field
2. **Run to the Mine** — Subway-Surfers-style 3-lane runner with delay
3. **Mining** — program the rover with drag-and-drop blocks, with a mid-mission solar-conjunction blackout

Story cards go between missions.

**Stretch:** 2-player boss fight, Mars base upgrade shop.

---

## 2. Non-negotiable core: the delay engine (`Link.gd`, autoload)

Everything depends on this, so build it first and test it.

- `var delay: float`: the one-way signal delay in seconds. Missions set it and may ramp it (`ramp_delay(to, seconds)`).
- **Uplink:** `send(cmd: Dictionary)` stores `{cmd, sent_at, arrive_at = now + delay}`. Each physics tick, deliver every command whose `arrive_at <= now` to the controlled craft (`signal command_arrived(cmd)`).
  - `in_flight_commands()` returns the pending ones with time remaining, for the HUD.
- **Downlink:** about 10 times a second, snapshot the craft's TRUE state (`position`, `rotation`, `velocity`, `hull`, `battery`, `lane`, …) with `arrive_at = now + delay`.
  - `displayed_state()` returns the newest arrived snapshot, interpolated between the two most recent, for smooth motion.
- **Visual rule:** the player's own craft is ALWAYS drawn from `displayed_state()` (old). Hazards on predictable paths (asteroids, road objects, falling rocks) are drawn LIVE, because Earth tracks them. The true craft is invisible except via the "telemetry predictor" power-up and the tutorial.
- **Packets for the HUD:** `packets_in_flight()` returns `{kind: "up"|"down", progress 0..1}`.
- **Radio:** `radio(line_id)` queues a radio line through the downlink so it plays `delay` seconds late.
- **History:** keep every true-state snapshot for the current mission run (`history`). A later story beat replays it.
- **Blackout:** `blackout(duration)` pauses both directions. Nothing is delivered; queues hold. `signal blackout_started` and `signal blackout_ended`.
- **Command landing point:** in the runner, a command sent now takes effect `delay` seconds from now. The rover on screen is `delay` seconds old, so on screen the command lands **2 · v · delay** metres ahead of the displayed rover. Expose `landing_distance(v)`.
- **Write a headless test** (`tests/test_link.gd`, runnable with `godot --headless -s tests/run_tests.gd`) covering:
  - commands arrive no earlier than `delay`
  - delivery order is preserved
  - snapshots interpolate correctly
  - the blackout holds and then releases

---

## 3. Look and rendering — "PS1 feed under a crisp HUD"

The 3D world is **deliberately low-res and grainy**. The HUD on top is **crisp, thin-lined and high-res**. That contrast is the core of the art direction: modern mission control watching an old, laggy stream.

**3D pipeline:**
- Render each mission's 3D scene into a `SubViewport` of **320×180**.
- Display it full-screen via a `TextureRect`/`SubViewportContainer` with **nearest-neighbour filtering**.
- Add a post-process `ShaderMaterial` on the displayed texture that:
  1. quantizes to 15-bit colour (5 bits per channel)
  2. applies a 4×4 Bayer ordered dither before quantizing
  3. optionally adds very faint scanlines
- **Models:** flat-shaded low-poly (deindexed meshes so normals are per-face). Use Godot primitives (`BoxMesh`, `PrismMesh`, `CylinderMesh` with few segments, `SphereMesh` with ~6 rings), or meshes built with `SurfaceTool`. Do not download assets.
  - Put every model behind a scene in `res://art/` so real assets (e.g. Kenney Space Kit) can be swapped in later.
- **Palette (Mars):**
  - sky gradient `#4E3040` → `#E2A684`
  - ground `#C2643E` / `#A04A2E` (vary per face)
  - road `#73361F` with `#D9A07A` edges and `#EBC09A` lane dashes
  - rock `#4E2617`
  - lava `#FF8A3D` (emissive)
  - rover body `#C9CCD4`, solar panel `#3E64A6`
  - crystals (Lumenite) `#5CE1E6` emissive
  - power-up crystal `#7CFFB0` emissive
- **Atmosphere:** strong distance fog (`Environment` depth fog), colour `#D89A7C`, plus a light haze band at the horizon. The dusty feel matters.
- **Landscape dressing** (background only, never in lanes): rolling hills, distant mesas, dirt piles, craters, scattered boulders, half-buried supply crates (grey box with a red stripe, glowing crystals beside it), meteor chunks with glowing cracks, and a distant erupting volcano.
- **Stream glitches** (`GlitchFX`):
  - At random intervals (roughly every 6–15 s), for 0.1–0.4 s, one of:
    - shift a horizontal band of rows sideways, with red/blue channel split
    - freeze the feed for 2–4 frames
    - repeat the previous frame
  - Show a small HUD tag: `PACKET LOSS · FRAME ####### REBUILT`.
  - **Rule:** never glitch within 1.0 s of a hazard reaching the rover, and never during a warning banner's final second. Glitches must add tension, never cause an unfair death.

**HUD:** a `CanvasLayer` at full resolution. Design reference resolution 1600×900; use anchors and containers so it scales to 1920×1080.
- **Fonts:** Chakra Petch for labels, JetBrains Mono for numbers (both are OFL Google Fonts). If you can't download them, use Godot's default font and add a TODO in `DECISIONS.md`.
- **Style:** dark translucent panels `rgba(6,10,18,0.72)`, 1 px borders `rgba(234,242,255,0.25)`, 4 px corner radius, text `#EAF2FF`, secondary text `#A9B6CC`, small caps-style labels with wide letter spacing.
- **Colour meaning (keep consistent everywhere):**
  - **cyan `#5CE1E6`** = commands going up
  - **amber `#FFB547`** = telemetry coming down, and delay readouts
  - **red `#FF5B5B`** = hazards
  - **green `#7CFFB0`** = power-ups
- **Thin white corner brackets** at the four screen corners frame the feed. Bottom-left shows a small `FEED 320×180 · 15-BIT · DOWNLINK x kbps` label.

---

## 4. HUD system (`HUD.tscn` + `HUD.gd`, shared by all missions)

Build these components with a small, stable API so mission code only calls the API.

1. **Link panel (top centre):**
   - EARTH · LIVE clock (`hh:mm:ss.s`)
   - a packet strip: Earth circle on the left, Mars circle on the right, cyan arrowheads moving right for each uplink packet, amber arrowheads moving left for each downlink packet, driven by `Link.packets_in_flight()`
   - LAST SIGNAL clock (Earth time minus delay)
   - a large amber **Δt x.x s** readout. When the delay changes, the number briefly pulses.
2. **Uplink queue (left):** one chip per in-flight command.
   - Each chip has an icon (↑ speed up, ↓ slow down, ← / → lane, jump, program-upload), a label, a thin cyan progress bar and the remaining seconds.
   - The chip nearest arrival gets a solid cyan border.
   - Chips slide out when the command arrives.
   - Draw the icons as thin vector lines; no emoji.
   - Show the control hints under the chips.
3. **Status panel (right):**
   - speed (big number plus a 7-segment bar)
   - slope gauge (small line icon plus "UPHILL +8%" / "DOWNHILL", with its effect)
   - power-up slot
   - hull segments
   - ore count
4. **Tracked identifiers.** `HUD.track(node: Node3D, kind: String, label: String, opts := {})` returns a handle; `HUD.untrack(handle)`.
   - Each frame, project the node with the 3D camera (`unproject_position`, then scale from 320×180 to HUD space) and draw crisp corner brackets sized to its projected bounding box, plus a short leader line to a label chip.
   - Kinds set the colour: `hazard` red, `powerup` green, `pickup` amber, `info` white.
   - Brackets follow the object **as it passes**, ease in when it enters range, and fade out once it's behind the camera.
   - Off-screen hazards that matter get an edge arrow.
   - **Falling-rock special case:** track BOTH the rock in the sky and its shadow on the ground. Draw a dashed red line between them, a red ellipse with corner brackets around the shadow, and a label `IMPACT · LANE n` with a live countdown in seconds. The shadow grows as impact approaches.
5. **Notifications.** `HUD.notify(text: String, kind: String, seconds := 3.0, subtext := "")`.
   - Non-urgent info that **slides in** (about 200 ms, eased) from the right below the link panel, **stays up** for `seconds`, then slides out.
   - They stack (max 3, oldest pushed out).
   - Examples: slope ("CREST AHEAD · then downhill +25% speed"), "SHIELD READY", "SUPPLY CRATE · ORE ×3", "DELAY NOW 2.0 s".
6. **Warning banners.** `HUD.banner(text: String, level: String, countdown := -1.0)`.
   - High-priority alerts as a wide band across the top third, under the link panel: dark red fill, red border, diagonal hazard stripes at both ends, bold text, and an optional big countdown.
   - Enters with a quick horizontal wipe and pulses gently while active.
   - Plays an alarm blip (placeholder: a generated tone).
   - Only one at a time. A higher-priority banner replaces a lower one.
   - Examples: `VOLCANO ERUPTION · LANES 2–3`, `IMPACT IMMINENT`, `SOLAR CONJUNCTION IN 10`, `LOSS OF SIGNAL`.
7. **Radio subtitles (bottom centre):** an amber `HOUSTON · +x.x s` tag (how late the line arrived) plus the line. Lines come from `Link.radio()`, so they are always late.
8. **Telemetry tag:** a small amber `TELEMETRY T−x.x s` chip anchored under the displayed rover.
9. **Loss-of-signal screen** for the blackout:
   - freeze the last received frame in greyscale with static over it
   - the packet strip line is cut by a yellow Sun icon
   - LAST SIGNAL frozen, with an "age" counter counting up
   - a centre card: `SOLAR CONJUNCTION / LOSS OF SIGNAL / link restored in mm:ss / ROVER RUNNING <program name>`
   - the uplink queue reads "Uplink offline: commands held on Earth"

---

## 5. Missions

### 5.1 Launch (tutorial, 60–90 s)

1. **Liftoff:** hold Space to throttle, release in the green zone. Delay 0.
2. **Climb out:** delay ramps 0 → 0.3 s while you steer around debris. Radio: "Signal delay now 0.3 seconds… you'll feel it."
3. **Asteroid field:** delay ramps 0.3 → 0.6 s.
   - The rocket moves freely in an x/y box (WASD); asteroids fly toward the camera.
   - Asteroids are tracked as hazards.
   - 3 hull hits allowed, then restart from a checkpoint.
4. **Tutorial helper:** a dashed outline shows the rocket's TRUE position, labelled "est. true position (tutorial only)". It's switched off near the end with the radio line "Telemetry predictor offline. You're on your own."
5. **End card:** hits and time, then "Next stop: Mars. Delay: 2 seconds."

### 5.2 Run to the Mine (60–90 s)

- **Delay:** 1.5 → 2.5 s, ramping. The rover auto-drives forward in **3 lanes** (camera behind and above, about 45°).
- **Inputs:** W speed up · S slow down · A/D lane · Space jump · E use power-up. All go through `Link.send()`.
- **Command markers:** each in-flight command is drawn ON THE ROAD as a cyan chevron where it will take effect (`Link.landing_distance(v)` ahead of the displayed rover), like Guitar Hero notes. Markers move as speed changes.
- **Speed:** three speed steps. Slowing down and speeding up are used to time gaps (e.g. let a falling rock land in front of you).
- **Slopes:** the road has a height profile with upslopes (speed ×0.8) and downslopes (speed ×1.25).
  - Show a slope notification about 2 s before each crest or dip.
  - Because landing distance depends on speed, slopes change where queued commands land. This is intended.
- **Hazards:**
  - rocks: change lane
  - lava cracks: jump
  - volcano eruptions: banner, then the target lane glows red about 3 s before a lava bomb lands
  - falling rocks: growing shadow plus IMPACT countdown
  - dust storm: fog thickens and visibility shortens
- **Pickups:** ore crystals in lanes, plus supply crates beside the track (bonus ore when passed close).
- **Power-ups**, one slot:
  - Shield: absorbs one hit
  - Booster: short burst of speed
  - Telemetry predictor: true position shown for 5 s
  - Signal boost: delay halved for 5 s
- **Martian encounter (stretch, behind a flag):**
  - A Solkin stands by the road. Their message types out letter by letter, delayed.
  - Pick one of two replies before it finishes. A good reply sets `GameState.solkin_trust += 1` and gives bonus ore.
- **Hull:** 3 hits. Losing restarts from a checkpoint.
- **The level ends** at the mine entrance.
- **Level data:** build the level from a data file (`levels/run_01.json` or a `Resource`): segments with slope, hazards with lane and distance, pickups. A designer should be able to rebalance without touching code.

### 5.3 Mining with blackout (2–3 min)

- **Map:** a 12×12 `GridMap` from a high 45° camera, same PS1 pipeline. Tiles: ground, rock (blocks), ore, ice, base pad.
- **Delay:** 5 s. Live driving is allowed but deliberately painful.
- **Goal:** collect N ore/ice and return to the base pad before the battery runs out.
- **Block editor** (Control panel on the right third of the screen, crisp HUD style):
  - A palette of blocks dragged into a vertical program list.
  - `repeat` and `if` blocks contain an indented child list (nesting allowed).
  - Conditions are picked from a dropdown.
  - Use Godot's built-in drag-and-drop (`_get_drag_data`, `_can_drop_data`, `_drop_data`). Blocks can be reordered and deleted.
  - Blocks:
    - actions: `forward N`, `turn left`, `turn right`, `drill`, `wait N`
    - control: `repeat N`, `repeat until <cond>`, `if <cond> … else …`
    - conditions: `rock ahead`, `ore here`, `battery low`, `at base`
- **Program format:** nested arrays/dicts, e.g. `[{op:"repeat", n:3, body:[{op:"forward", n:2}, {op:"drill"}]}]`. Make it serialisable to JSON for save/load and debugging.
- **Upload:** the Upload button sends the program through `Link` as one packet. Transit time = delay + size / bandwidth. A program-upload chip appears in the uplink queue.
- **Interpreter:**
  - Runs one action per 0.5 s step on the TRUE rover.
  - Highlights the active block. The highlight comes from telemetry, so it's late.
  - Runs until the program ends, the battery is empty, or it crashes.
  - Crashing into rock damages the rover and stops the program.
- **Blackout:** about 40 s into level 4c:
  1. Banner `SOLAR CONJUNCTION IN 10` with a countdown.
  2. Then `Link.blackout(30)` and the loss-of-signal screen.
  3. During the blackout a scripted rockfall changes part of the map. Programs using `if rock ahead` survive; blind `forward` programs crash.
  4. When the link returns, show what happened, with a radio line hinting it wasn't natural.
- **Levels:**
  - 4a: straight line to ore (teaches upload)
  - 4b: needs `repeat`
  - 4c: blackout plus rockfall (needs `if`)

---

## 6. Story delivery

- **Opening cutscene:** keep it as a separate video file; leave a stub `scenes/Intro.tscn` that plays `res://video/intro.ogv` if present, else shows a title card.
- **Between missions:** full-screen **story cards**, made of 1–3 short lines of text on a dark panel with an optional image slot, then "Continue".
  - Content lives in `story/cards.json`.
  - Seed these beats:
    1. Launch: "That asteroid field is denser than predicted…"
    2. Landing: "a freak dust storm, right over the site"
    3. Run: strange tracks; first Solkin sighting
    4. Mining: the Lumenite crystals trap light and release it later; the blackout rockfall "was placed, not fallen"
  - Later beats (stretch):
    - an Echo destroys a sample ship that telemetry showed as fine
    - a reveal card replays the player's own `Link.history` with saboteurs drawn in
    - boss
    - epilogue: a late thank-you packet from the Solkin
- **Radio lines** (`story/radio.json`, ids → text and optional audio file) are used by missions through `Link.radio()`.

---

## 7. Audio (placeholders are fine)

- **Bus layout:**
  - `Radio`: band-pass filter plus a little distortion
  - `Music`: an `AudioEffectDelay` whose delay and feedback scale with `Link.delay`, so the music drifts out of sync as the delay grows
  - `SFX`
- Generate placeholder tones with `AudioStreamGenerator` (alarm blip, packet tick, impact). Leave clear swap points for recorded audio.

---

## 8. Project structure and conventions

```
res://
  autoload/   Link.gd  GameState.gd  Tuning.gd  Strings.gd  Debug.gd
  hud/        HUD.tscn HUD.gd + components (LinkPanel, UplinkQueue, StatusPanel, Tracker, Notifications, Banner, Radio, LOS)
  fx/         ps1_post.gdshader  GlitchFX.gd
  art/        rover.tscn rock.tscn crate.tscn crystal.tscn volcano.tscn …  (procedural placeholders)
  missions/   launch/  run/  mining/  (one owner per folder)
  blocks/     BlockEditor.tscn  Interpreter.gd  blocks/*.tscn
  levels/     run_01.json  mining_4a.json …
  story/      cards.json radio.json
  tests/      run_tests.gd test_link.gd test_interpreter.gd
  Main.tscn   (mission flow: title → intro → launch → card → run → card → mining → end)
```

- **`Tuning.gd`:** every gameplay number (delays, speeds, slope multipliers, timings, glitch rates) lives here.
- **`GameState.gd`:** ore, hull carry-over, `solkin_trust`, unlocked missions.
- **Debug keys (`Debug.gd`):**
  - F1 skip mission
  - F2/F3 delay −/+ 0.5 s
  - F4 trigger blackout
  - F5 toggle true-position ghost
  - F6 force a glitch
  - F7 spawn falling rock
- **Demo mode:** a `--demo` command-line flag (or a menu toggle) shortens every mission so Launch → Run → Mining fits in about 2 minutes.
- **Ownership** (three people work in parallel, so avoid editing another owner's scenes; communicate through the APIs above):
  - **Owner A:** `autoload/`, `hud/`, `fx/`, audio
  - **Owner B:** `missions/launch/`, `missions/run/`, `art/`
  - **Owner C:** `missions/mining/`, `blocks/`
- **Commits:** keep them small and frequent, with clear messages.
- **After each change**, run the game headless for a few seconds (`godot --headless --quit-after 600`) and the tests, and fix all errors and warnings before moving on.

---

## 9. Milestones and acceptance checks

Work in this order. Don't start the next milestone until the current checks pass. If you are one of three parallel agents, take your owner's milestones after M1.

- **M0 — Skeleton (A):**
  - project, autoloads, folders, debug keys
  - PS1 pipeline on a test scene with a spinning low-poly rover in fog
  - ✅ grainy, dithered 320×180 look visible; HUD text crisp on top
- **M1 — Link (A):**
  - `Link.gd` plus tests
  - a test scene where you drive a cube with arrow keys under a 2 s delay, a ghost shows the true position, and packet arrows move on a basic strip
  - ✅ tests pass; delay feels right
- **M2 — HUD (A):**
  - all HUD components and APIs from §4, with a HUD demo scene that fires each one
  - ✅ notifications slide in, hold, slide out
  - ✅ a banner wipes in with countdown and alarm
  - ✅ a tracked object keeps its brackets as it passes the camera
  - ✅ the falling-rock tracker shows shadow, dashed line and countdown
- **M3 — Run (B):**
  - runner with lanes, speed steps, slopes, command markers on the road, all hazards, pickups, power-ups, glitches, level from data
  - ✅ completable in about 75 s; markers visibly shift with speed and slope; the falling rock is dodgeable by slowing down
- **M4 — Launch (B):**
  - ✅ tutorial completable; the true-position helper turns off with the radio line
- **M5 — Mining (C):**
  - grid, block editor, interpreter, upload, levels 4a–4c, blackout with rockfall and LOS screen
  - ✅ an `if rock ahead` program survives 4c; a blind program crashes
  - ✅ interpreter tests pass
- **M6 — Flow (A):**
  - Main flow, story cards, radio content, demo mode
  - ✅ a full run in demo mode lasts about 2 minutes with no errors
- **M7 — Stretch:**
  - **Mars base / upgrade shop** between missions, spending ore. Upgrades:
    - Comms: laser comms (more bandwidth), relay satellite (−delay)
    - Autonomy: crash-avoidance auto-brake, more program slots
    - Sensors: lidar unlocks an `obstacle 2 ahead` block, ground radar shows ore
    - Materials: drill bits, wheels, heat shield
  - **2-player boss:**
    - The Mars player sees the true local state; the Earth player aims an orbital laser and sees the boss with delay.
    - The boss projects fake telemetry copies, drawn in an amber wireframe "raw telemetry" style; only the Solkin-marked one is real.
    - Networking: ENet over LAN/hotspot first; WebSocket relay for internet play if time allows. The game delay is injected in code, not by the network.

When you finish each milestone, update `README.md` with how to run it, the controls, and what's left. Record any assumptions in `DECISIONS.md`.
