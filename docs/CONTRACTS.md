# Contracts — Last Signal

The public APIs that the three ownership areas share. **Mission code talks to other areas only through these.**

Changing anything here needs the lead's approval, an update to this file in the same PR, and a heads-up to the affected workers. Adding a new optional key or a new method is still a contract change, but it is usually approved quickly. Ask first.

Stubs for everything below are on `main`, compile, and return sensible defaults.

**Change briefs** in `docs/change-briefs/` sit on top of the build prompt; where they conflict, the brief wins. CB-001 (camera tiers, minimal HUD, natural terrain, mining sites and live hazards) is adopted: its contract additions are marked *CB-001* below and collected in §9–§10.

## 0. Ground rules

- Godot **4.7.2**, GDScript only. Run it with `tools/godot.sh` (never a bare `godot`).
- Autoload order: `Tuning, Strings, Controls, GameState, Link, Audio, HUD, Debug`. Only the lead edits `project.godot`.
- Input actions (registered in `Controls.gd`): `move_up` (W/↑), `move_down` (S/↓), `move_left` (A/←), `move_right` (D/→), `primary` (Space), `use_powerup` (E).
- Every gameplay number lives in `autoload/Tuning.gd`, in your area's section. Use `Tuning.pick(normal, demo)` for values that are shorter in demo mode.
- Player-facing names (Solkin, Echoes, Lumenite, HOUSTON…) come from `Strings.gd`.
- Commit the `*.uid` and `*.import` files Godot generates. Never commit `.godot/`.
- Hand-written `.tscn` files are fine. Building node trees in code is also fine.

## 1. Link (autoload) — the delay engine

Two clocks. `Link.now` is mission time and always advances. `Link.link_time` stops during a blackout; every `arrive_at` is in `link_time`, which is how a blackout holds the queues.

```gdscript
signal command_sent(entry: Dictionary)      # entry as in in_flight_commands()
signal command_arrived(cmd: Dictionary)     # deliver to the TRUE craft
signal delay_changed(new_delay: float)
signal radio_arrived(line_id: String, lateness: float)
signal blackout_started(duration: float)
signal blackout_ended

var delay: float                 # effective one-way delay (s) = base_delay * delay_scale * dev_scale; what everything reads.
                                 # Assigning sets the base delay and cancels a running ramp. Changes emit delay_changed.
var base_delay: float            # read-only: the delay before delay_scale (what ramp_delay moves)
var delay_scale: float           # default 1.0; e.g. 0.5 for signal boost. A running ramp continues underneath. reset() sets 1.0
var dev_scale: float             # default 1.0; difficulty/dev multiplier (dev panel, - / = keys). Effective delay =
                                 # base_delay * delay_scale * dev_scale. NOT reset by reset(); persists across missions
var downlink_scale: float        # default 1.0; telemetry snapshots and radio lines arrive after delay * downlink_scale
                                 # (0 = live video, only commands delayed). Uplink, landing_distance and in-flight
                                 # commands are unaffected. reset() does NOT change it; Mission._enter_tree sets it
                                 # from Tuning.DOWNLINK_SCALE[<mission id from the scene path>]; Main sets 1.0 between missions.
var now: float
var link_time: float
var history: Array[Dictionary]   # every true-state snapshot this run, each with "t"
var auto_step: bool              # tests set false and call advance(dt)

func reset(new_delay := 0.0) -> void         # call at the start of every mission run / restart
func set_craft(craft: Object) -> void        # craft implements get_true_state() -> Dictionary
func ramp_delay(to: float, seconds: float) -> void
func nudge_delay(d: float) -> void          # shift base delay and a running ramp's endpoints by d (>= 0); ramp continues
func send(cmd: Dictionary) -> int            # returns the command id
func in_flight_commands() -> Array[Dictionary]  # {id, cmd, sent_at, arrive_at, remaining, progress}
func packets_in_flight() -> Array[Dictionary]   # {kind:"up"|"down", what:"cmd"|"telemetry"|"radio", progress, id}
func radio(line_id: String) -> void          # id from story/radio.json; arrives `delay` late
func displayed_state() -> Dictionary         # what Earth sees; {} until the first snapshot arrives
func true_state() -> Dictionary              # live; ghost / tutorial / predictor ONLY
func displayed_age() -> float                # age in seconds of what is on screen
func landing_distance(v: float) -> float     # 2 * v * delay
func blackout(duration: float) -> void
func is_blackout() -> bool
func blackout_remaining() -> float
func advance(dt: float) -> void
```

**How a mission uses it**

1. In `_ready`: `Link.reset(start_delay)`, then `Link.set_craft(self_or_craft)`, then connect `Link.command_arrived`.
2. Player input → `Link.send({...})`. Never apply input to the craft directly.
3. `command_arrived` → apply to the TRUE craft (simulated in `_physics_process`).
4. Each frame, draw the craft from `Link.displayed_state()`. If it is `{}`, draw the craft at its start pose.
5. Hazards and pickups are drawn live.

**True-state snapshot** (`get_true_state()`): a flat Dictionary. Floats, `Vector2` and `Vector3` are interpolated; a float under the key `rotation` uses `lerp_angle`; everything else takes the newest value. Link adds `t`. Standard keys (use those that apply): `position: Vector3`, `rotation: float` (yaw, radians), `velocity: Vector3`, `hull: int`, `battery: float` (0..1), `lane: int`, `speed: float`, `speed_step: int`, `distance: float` (runner: metres along the road), `boost_left: float` (run: seconds of booster left; command markers predict with it), `powerup: String` (runner: the slot, `""|"shield"|"booster"|"predictor"|"signal_boost"`), `shield: bool` (runner: a used shield is waiting to absorb the next hit), `active_block: Array` (mining: path of the running block, see §5), `program_state: String` (`"idle"|"running"|"done"|"crashed"`).

During a blackout, snapshots still go into `history` but are never transmitted. Commands sent during a blackout are held and continue their transit when it ends.

### Command dictionary

`{"type": String, ...}`. `type` picks the HUD chip icon and label.

| type | extra keys | used by |
|---|---|---|
| `speed_up`, `slow_down` | | run |
| `lane_left`, `lane_right` | | run |
| `jump` | | run |
| `use_powerup` | optional `kind: String`: the power-up Earth saw in the slot. The rover uses the slot only if it still holds that kind; a missing kind counts as an empty slot, so the command does nothing | run |
| `axis` | `x: float`, `y: float` (−1..1, sent when the held direction changes) | launch |
| `throttle` | `on: bool` | launch |
| `forward`, `turn_left`, `turn_right`, `drill` | | mining (live driving) |
| `program` | `name: String`, `program: Array` (§5), `size_bytes: int` | mining (upload) |
| `abort` | | mining, CB-001: stop the program now |
| `retreat` | | mining, CB-001: run the built-in return-to-base routine |
| `reply` | `choice: int` (0-based reply index) | run / Solkin encounter (behind `GameState.flags.solkin_encounter`, off) |

Optional on any command: `label: String` overrides the chip text. If `size_bytes` is present, transit = `delay + size_bytes / Tuning.BANDWIDTH_BYTES_PER_S`. Delivery order always matches send order.

## 2. HUD (autoload scene `res://hud/HUD.tscn`)

One HUD for all missions. It reads `Link` by itself for the link panel, uplink queue, radio subtitles, telemetry tag and loss-of-signal screen; missions do not drive those.

```gdscript
func set_mode(mode: String) -> void     # "" hidden | "launch" | "run" | "mining"
func clear() -> void                    # drop tracks, notifications, banner, radio; call at mission start
func set_status(values: Dictionary) -> void   # merged into the status panel, keys below
func set_hints(text: String) -> void    # control hints under the uplink chips
func track(node: Node3D, kind: String, label: String, opts := {}) -> int
func update_track(handle: int, label: String, opts := {}) -> void
func untrack(handle: int) -> void       # safe on unknown handles; freed nodes untrack themselves
func notify(text: String, kind := "info", seconds := 3.0, subtext := "") -> void
func banner(text: String, level := "warning", countdown := -1.0) -> void
func clear_banner() -> void
func set_telemetry_anchor(node: Node3D) -> void   # the DISPLAYED craft node
func set_program_name(program_name: String) -> void   # for the loss-of-signal card
func set_feed(feed: Node) -> void       # called by FeedView, not by missions
func set_objective(title: String, text: String, progress := -1.0, detail := "") -> void   # CB-001: top-right objective; progress 0..1 draws the thin line
```

- **`set_status` keys** (all optional): `speed: float` (km/h shown), `speed_step: int`, `speed_steps: int`, `slope_label: String` ("UPHILL +8%"), `slope_effect: String`, `slope: float` (−1..1 for the icon), `powerup: String` (`""|"shield"|"booster"|"predictor"|"signal_boost"`), `hull: int`, `hull_max: int`, `shield_armed: bool` (a used shield is waiting to absorb the next hit; shown beside the hull even when the slot holds another power-up), `ore: int`, `ore_goal: int`, `battery: float` (0..1, mining).
- **`track` kinds:** `hazard` (red), `powerup` (green), `pickup` (amber), `info` (white), `falling_rock`.
- **`track` opts:** `size: Vector3` (world-space box for the brackets, default 1 m cube), `edge_arrow: bool` (show an edge arrow when off-screen).
- **`falling_rock`:** `node` is the rock in the sky. opts: `shadow: Node3D` (required), `lane: int`, `impact_at: float` (a `Link.now` timestamp). The HUD draws the dashed line, the shadow ellipse and `IMPACT · LANE n` with the countdown.
- **`notify` kinds:** `info`, `hazard`, `powerup`, `pickup`, `delay`.
- **`banner` levels**, low to high priority: `warning`, `danger`, `critical`. A higher level replaces a lower one. With `countdown > 0` the banner counts down and removes itself; otherwise call `clear_banner()`.

## 3. FeedView (`class_name FeedView`, `res://fx/FeedView.gd`)

The camera feed pipeline; CB-001 calls it `CameraFeed`, and `FeedView` is that class (not renamed, so mission code is untouched). Every mission renders its 3D world through one. It shows the feed at the current camera tier (§9).

```gdscript
var feed := FeedView.new()
add_child(feed)
feed.world.add_child(my_3d_root)        # the SubViewport (320x180); include a current Camera3D,
                                         # a WorldEnvironment and lights

func camera() -> Camera3D
func project(world_pos: Vector3) -> Vector2   # world -> HUD/screen coordinates
func is_behind(world_pos: Vector3) -> bool
func suppress_glitch(seconds: float) -> void  # call when a hazard is ≤ 1 s from the craft
func force_glitch() -> void
var tier: int                                 # CB-001: the tier being shown (1-4)
func apply_tier(tier: int) -> void            # CB-001: called on GameState.camera_tier_changed; must work at runtime
```

The viewport is no longer always 320×180: it follows the tier. Never hard-code 320×180 in mission code; use `feed.project()` for screen positions.

Helpers shipped with the pipeline (use them rather than rolling your own):

```gdscript
# MarsEnvironment (res://fx/MarsEnvironment.gd): sky gradient, depth fog, sun, ambient.
feed.world.add_child(MarsEnvironment.new())
var fog_begin: float; var fog_end: float       # metres; tween these for the dust storm
func set_visibility(begin: float, end: float) -> void

# LowPoly (res://fx/LowPoly.gd): flat-shaded parts.
static func flat(mesh: Mesh) -> ArrayMesh                       # deindex so normals are per face
static func material(color: Color, emission_energy := 0.0) -> StandardMaterial3D
static func part(mesh: Mesh, color: Color, pos := Vector3.ZERO, emission_energy := 0.0) -> MeshInstance3D
```

Crisp 2D UI (block editor, end cards) goes in your own `CanvasLayer` or `Control` on top of the feed, below the HUD (`HUD.layer` is 10).

## 4. GameState, Tuning, Strings, Debug, Audio

```gdscript
# GameState
signal ore_changed(ore: int); signal hull_changed(hull: int)
signal camera_tier_changed(tier: int); signal site_changed(site_id: String)   # CB-001
var camera_tier: int           # CB-001: 1-4 (Mk I-IV); assigning emits camera_tier_changed
var sites: Dictionary          # CB-001: site id -> {state, explored}; see §10
func site_state(id) -> String; func set_site_state(id, state) -> void
func site_explored(id) -> float; func set_site_explored(id, fraction) -> void
var demo_mode: bool            # --demo
var ore: int; var hull: int; var solkin_trust: int
var unlocked_missions: Array[String]
var flags: Dictionary          # feature flags; GameState.flag("solkin_encounter")
var results: Dictionary        # mission id -> result passed to finish()
func flag(name: String) -> bool
func unlock(mission_id: String) -> void
func reset() -> void
func has_arg(name: String) -> bool             # user args after `--`
func arg_value(name: String, default := "") -> String

# Tuning
func pick(normal: Variant, demo: Variant) -> Variant

# Debug
signal skip_mission                 # F1 (Main handles it)
signal ghost_toggled(on: bool)      # F5; also Debug.show_ghost
signal spawn_falling_rock           # F7 (run mission listens)
# F2/F3 call Link.nudge_delay(-/+0.5) (a running ramp continues); F4 calls Link.blackout; F6 calls force_glitch on group "feed_view";
# F8 cycles GameState.camera_tier Mk I..IV (CB-001); F9 cycles Link.downlink_scale 1.0 / 0.5 / 0.0. Both notify on the HUD.
# Keys without the Fn row (handled in Debug._input, before any GUI, so the block editor never sees them):
#   ` or § (key left of 1) toggles the dev panel; - and = lower/raise Link.dev_scale by 0.1 (0.0-1.5, notifies);
#   Shift+Enter = F1 (skip the current mission or screen).
# Dev panel (autoload/DevPanel.gd, owned by Debug, CanvasLayer 100 above everything, mouse only, never takes focus):
#   delay slider (dev_scale), downlink 0/0.5/1, camera Mk I-IV, SKIP MISSION, TRIGGER BLACKOUT, REFILL HULL,
#   FORCE GLITCH, and a status line (step, Link.now, base and effective delay).

# Audio (placeholder tones)
func sfx(id: String) -> void        # "alarm" "packet" "impact" "pickup" "powerup" "upload" "click"
func music(track: String) -> void   # "launch" "run" "mining" "" (stop)
```

**Capture** (any scene): `tools/godot.sh --path . <scene.tscn> -- --capture=out/x.png --capture-after=3.0` saves the whole window and quits. It needs a real renderer, so no `--headless`. Extra flags a mission may read with `GameState.arg_value`: `--demo`, `--mission=<id>` (Main), and your own for capture set-ups (e.g. `--level=4c`).

## 5. Program JSON (mining)

A program is an `Array` of block dictionaries. It must survive `JSON.stringify` → `JSON.parse_string` unchanged (numbers may come back as floats; the interpreter must accept `3.0` for `n`).

```json
[
  {"op": "repeat", "n": 3, "body": [
    {"op": "forward", "n": 2},
    {"op": "if", "cond": "rock_ahead",
      "then": [{"op": "turn_left"}],
      "else": [{"op": "drill"}]}
  ]},
  {"op": "repeat_until", "cond": "at_base", "body": [{"op": "forward", "n": 1}]}
]
```

| op | keys |
|---|---|
| `forward` | `n` (tiles, ≥ 1) |
| `turn_left`, `turn_right`, `drill` | |
| `wait` | `n` (steps) |
| `repeat` | `n`, `body` |
| `repeat_until` | `cond`, `body` |
| `if` | `cond`, `then`, `else` (may be `[]`) |

Conditions: `rock_ahead`, `ore_here`, `battery_low`, `at_base`; CB-001 adds `quake_warning`, `eruption_warning`, `debris_overhead`, `in_danger_zone` (the rover's tile is inside an announced hazard area). CB-001 also adds the action op `move_to_safe_tile` (no keys; one step per tile moved). Optional: `"not": true` on any block with a `cond`.

**Block path** (for the late highlight, sent in telemetry as `active_block`): an Array alternating index and child-list name, e.g. `[0, "body", 1, "then", 0]`. `[]` means nothing is running.

**`size_bytes`** for upload = `JSON.stringify(program).length()`.

`blocks/Interpreter.gd` (`class_name Interpreter`) has no scene or autoload dependencies and is tested headless in `tests/test_interpreter.gd`. The world object implements `check(cond) -> bool`, `act(op) -> bool` (false = crashed) and `battery() -> float`. An empty battery ends the program as `program_state: "done"` (`stop_reason == "battery"`); after a crash `active_block` stays on the block that crashed; `repeat_until` tests its condition before each pass.

## 6. Mission (`class_name Mission`, `res://missions/Mission.gd`)

The root node of each mission scene extends `Mission`.

```gdscript
signal finished(result: Dictionary)
func finish(result := {}) -> void    # call once on completion; Main shows the next card
```

- Scenes: `res://missions/launch/Launch.tscn`, `res://missions/run/Run.tscn`, `res://missions/mining/Mining.tscn`. Keep these paths.
- Each scene must also run on its own: `tools/godot.sh --path . res://missions/run/Run.tscn`.
- In `_ready`: `Link.reset(...)`, `HUD.clear()`, `HUD.set_mode("<id>")`.
- Checkpoint restarts happen inside the mission (call `Link.reset` again). `finish` is only for success.
- `result` keys for the end card: `hits: int`, `time: float`, `ore: int`, plus anything else.
- Add ore with `GameState.ore += n`. Missions own their hull during play and write `GameState.hull` on finish.
- Demo mode: read durations and lengths through `Tuning.pick`. Target lengths in demo mode: launch 30 s, run 40 s, mining 50 s.

## 7. Data files

- `story/radio.json`: `{line_id: {"text": String, "audio": String}}`. Add lines for your mission here (append only; one line per id).
- `story/cards.json`: `{card_id: {"lines": [String], "image": String}}`.
- `levels/run_01.json`, `levels/mining_4a.json` …: format owned by the mission's owner; document it in a comment block at the top of the loader script.

## 8. Tests

`tests/test_*.gd`, each `extends "res://tests/TestCase.gd"`; methods named `test_*`; optional `before()` / `after()`. Use `check`, `check_eq`, `check_near`. Tests may `await`. Run everything CI runs with `tools/check.sh`.

## 9. Camera tiers (CB-001 §1–§3)

The feed quality is the player's camera tier. Same scene and assets at every tier; only the capture pipeline changes.

- `GameState.camera_tier` (1–4) is the single source. `FeedView.apply_tier` follows it. `Mission` sets it from `Tuning.CAMERA_TIER_START[<mission id>]` on entering the tree (Launch 1, Run 1, Mining 2). Run raises it to 2 part-way. **F8** cycles it.
- `Tuning.CAMERA_TIERS[tier - 1]`: `name`, `label` (for the HUD badge), `size` (`(0,0)` = window), `linear` (upscale filter), `levels`, `dither`, `grain`, `volumetric`, `ssao`, `glitch_rate` (multiplies how often glitches fire). Worker A owns the numbers and may add keys.
- **Build for Mk IV first** (CB-001 §2): one low sun in front of the camera with shadows, ACES tonemap, glow, SSAO, volumetric fog. Lower tiers only degrade the image. `MarsEnvironment` (Worker A) carries the lighting rig and turns features on and off per tier; missions keep adding one `MarsEnvironment` and do not add their own lights or `WorldEnvironment`.
- Models must look right at Mk IV: smooth or flat shading with clean shapes, real materials (no reliance on the dither to hide seams).
- The HUD shows the tier as a badge under the link clocks, e.g. `CAM MK II  400×225 · 15-BIT`.
- Targets: Mk I `docs/design/01` and `04`; Mk II `06` and `08`; Mk IV `07` and `09`; Mk III in between.
- **Road and lanes (CB-001 §3, all tiers including Mk I):** a packed-dirt track with ruts, bumps and a soft edge; no painted edge lines or lane dashes. Lanes read from the rover's projected cyan lane guides (dashed, fading with distance), kept subtle. Bumps are visual plus light pitch/roll only: they never change lane, speed or hull.

## 10. Mining sites and live hazards (CB-001 §5)

**Sites.** `GameState.sites`: `plains_of_dust`, `ash_ridge`, `deep_canyon`, `polar_rim`; each `{"state": "locked"|"available"|"explored"|"depleted", "explored": 0..1}`. Site data lives in `levels/sites/<site>.json` (owner C; document the format at the top of the loader): name, danger 1–5, resources, hazards, unlock requirement, recommended camera tier, and the mining levels it hosts. Deep Canyon hosts level 4c. Demo scope: all four on the globe, Deep Canyon playable, the others locked.

**HazardDirector** (`class_name HazardDirector`, `res://missions/mining/HazardDirector.gd`, one per mission):

```gdscript
signal hazard_warned(h: Dictionary)
signal hazard_struck(h: Dictionary)
static func min_warning_lead(delay: float) -> float      # 2 * delay + 2
func schedule(hazard_def: Dictionary) -> Dictionary      # emits hazard_warned at once; returns h
func pending() -> Array[Dictionary]
func clear() -> void
```

- `hazard_def`: `{"type": "quake"|"eruption"|"debris"|"echo", "tiles": Array[Vector2i], "lead": float, ...}`. The director raises `lead` to `min_warning_lead(Link.delay)` and never shortens it. `h` adds `id`, `warned_at`, `strike_at` (`Link.now` times).
- The warning is a fact Earth is told directly (banner plus a tracked area with a countdown); it is not delayed telemetry. The strike happens on Mars at `strike_at`; its result reaches Earth through telemetry as usual.
- Two ways to survive: react with `abort` / `retreat` (normal delay; on arrival they pre-empt the running program), or prepare with the new conditions and `move_to_safe_tile`.
- Echo sighting (Deep Canyon only): the rover's *displayed* position lies for N seconds; fake telemetry renders with Mk I artefacts whatever the camera tier.

**Flow.** Title → Globe → Mission (CB-001 §5.1). The globe screen is `scenes/Globe.tscn` (owner A); it reads `GameState.sites` and the site JSON, and marks a site explored when its mission finishes.
