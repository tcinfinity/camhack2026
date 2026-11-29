# Contracts — Last Signal

The public APIs that the three ownership areas share. **Mission code talks to other areas only through these.**

Changing anything here needs the lead's approval, an update to this file in the same PR, and a heads-up to the affected workers. Adding a new optional key or a new method is still a contract change, but it is usually approved quickly. Ask first.

Stubs for everything below are on `main`, compile, and return sensible defaults.

**Change briefs** in `docs/change-briefs/` sit on top of the build prompt; where they conflict, the brief wins. CB-001 (camera tiers, minimal HUD, natural terrain, mining sites and live hazards) is adopted: its contract additions are marked *CB-001* below and collected in §9–§10. CB-002 (opening sequence, endless surface runs, economy, deep digs) is adopted on top of it and wins where they conflict: see §11–§13. CB-003 (base, ice, Earth logistics, combat, bosses, story) is adopted on top: its contracts and stubs are in §14.

## 0. Ground rules

- Godot **4.7.2**, GDScript only. Run it with `tools/godot.sh` (never a bare `godot`).
- Autoload order: `Tuning, Strings, Controls, GameState, Link, Economy, Loadout, RunState, SiteRegistry, Buildings, Shipments, StoryDirector, Cutscene, Combat, Bosses, SaveGame, Audio, HUD, Debug`. Only the lead edits `project.godot`.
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
signal command_confirmed(cmd: Dictionary)   # CB-002: telemetry showing its effect is back on Earth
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
var now: float
var link_time: float
var history: Array[Dictionary]   # every true-state snapshot this run, each with "t"
var auto_step: bool              # tests set false and call advance(dt)

func reset(new_delay := 0.0) -> void         # call at the start of every mission run / restart
func set_craft(craft: Object) -> void        # craft implements get_true_state() -> Dictionary
func ramp_delay(to: float, seconds: float) -> void
func nudge_delay(d: float) -> void          # shift base delay and a running ramp's endpoints by d (>= 0); ramp continues
func send(cmd: Dictionary, delay_mode := "link") -> int   # returns the command id; delay_mode: §14
func in_flight_commands() -> Array[Dictionary]  # {id, cmd, sent_at, arrive_at, remaining, progress}
func command_states() -> Array[Dictionary]      # CB-002: {id, cmd, state, sent_at, arrive_at}; state "sent"|"received"|"confirmed"
func command_status() -> String                 # CB-002 summary: "idle"|"sent"|"received"|"confirmed"
func packets_in_flight() -> Array[Dictionary]   # {kind:"up"|"down", what:"cmd"|"telemetry"|"radio", progress, id}
func radio(line_id: String) -> void          # id from story/radio.json; arrives Tuning.FEED_DELAY late
func displayed_state() -> Dictionary         # what Earth sees; {} until the first snapshot arrives
func true_state() -> Dictionary              # live; ghost / tutorial / predictor ONLY
func displayed_age() -> float                # age in seconds of what is on screen
func landing_distance(v: float) -> float     # v * (delay + Tuning.FEED_DELAY), CB-003 §0
func set_delay_override(delay_s: float, seconds: float) -> void   # CB-003, §14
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
| `bank` | | run, CB-002: launch the hold to orbit at the next uplink pad |
| `return` | | run, CB-002: head for extraction and end the run |
| `tilt` | `x: float`, `y: float` (−1..1) | landing, CB-002 |
| `cutoff` | | landing, CB-002: cut the engines |
| `use` | `item: String` (a consumable id) | dig, CB-002: use a consumable by hand while the link is up |
| `abort` | | mining, CB-001: stop the program now |
| `retreat` | | mining, CB-001: run the built-in return-to-base routine |
| `reply` | `choice: int` (0-based reply index) | run / Solkin encounter (behind `GameState.flags.solkin_encounter`, off) |

Optional on any command: `label: String` overrides the chip text. If `size_bytes` is present, transit = `delay + size_bytes / Tuning.BANDWIDTH_BYTES_PER_S`. Delivery order always matches send order.

## 2. HUD (autoload scene `res://hud/HUD.tscn`)

One HUD for all missions. It reads `Link` by itself for the link panel, uplink queue, radio subtitles, telemetry tag and loss-of-signal screen; missions do not drive those.

```gdscript
func set_mode(mode: String) -> void     # "" hidden | "launch" | "landing" | "run" | "mining" | "dig"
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
signal teach_done(element_id: String)                  # CB-002
func teach(element_id: String, text: String) -> void   # CB-002 pause-and-teach; await HUD.teach_done
func is_teaching() -> bool
```

- **`set_status` keys** (all optional): `speed: float` (km/h shown), `speed_step: int`, `speed_steps: int`, `slope_label: String` ("UPHILL +8%"), `slope_effect: String`, `slope: float` (−1..1 for the icon), `powerup: String` (`""|"shield"|"booster"|"predictor"|"signal_boost"`), `hull: int`, `hull_max: int`, `shield_armed: bool` (a used shield is waiting to absorb the next hit; shown beside the hull even when the slot holds another power-up), `ore: int`, `ore_goal: int`, `battery: float` (0..1, mining); CB-002: `unbanked: int` (amber), `banked: int`, `cargo_max: int`, `depth: float` (metres, dig).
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
func set_quality(q: float) -> void            # #121: 1.0 native .. 0.0 about Mk I, instead of tiers; cheap to tween
func clear_quality() -> void                  # back to the camera tier's picture
var quality: float                            # -1.0 while the tier is in charge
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
# F8 cycles GameState.camera_tier Mk I..IV (CB-001); F9 cycles Tuning.FEED_DELAY 0 / 0.5 / 2.0 s. Both notify on the HUD.
# Keys without the Fn row (handled in Debug._input, before any GUI, so the block editor never sees them):
#   ` or § (key left of 1) toggles the dev panel; - and = lower/raise Link.dev_scale by 0.1 (0.0-1.5, notifies);
#   Shift+Enter = F1 (skip the current mission or screen).
# Dev panel (autoload/DevPanel.gd, owned by Debug, CanvasLayer 100 above everything, mouse only, never takes focus):
#   delay slider (dev_scale), feed delay 0/0.5/2 s, camera Mk I-IV, SKIP MISSION, TRIGGER BLACKOUT, REFILL HULL,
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
static func min_warning_lead(delay: float) -> float      # delay + Tuning.FEED_DELAY + 2
func schedule(hazard_def: Dictionary) -> Dictionary      # emits hazard_warned at once; returns h
func pending() -> Array[Dictionary]
func clear() -> void
```

- `hazard_def`: `{"type": "quake"|"eruption"|"debris"|"echo", "tiles": Array[Vector2i], "lead": float, ...}`. The director raises `lead` to `min_warning_lead(Link.delay)` and never shortens it. `h` adds `id`, `warned_at`, `strike_at` (`Link.now` times).
- The warning is a fact Earth is told directly (banner plus a tracked area with a countdown); it is not delayed telemetry. The strike happens on Mars at `strike_at`; its result reaches Earth through telemetry as usual.
- Two ways to survive: react with `abort` / `retreat` (normal delay; on arrival they pre-empt the running program), or prepare with the new conditions and `move_to_safe_tile`.
- Echo sighting (Deep Canyon only): the rover's *displayed* position lies for N seconds; fake telemetry renders with Mk I artefacts whatever the camera tier.

**Flow.** Title → Globe → Mission (CB-001 §5.1). The globe screen is `scenes/Globe.tscn` (owner A); it reads `GameState.sites` and the site JSON, and marks a site explored when its mission finishes.

## 11. Economy, loadout, run state, sites and saves (CB-002 §2–§4)

Five autoloads. Amounts and costs are Dictionaries of resource id → int; resource ids are `iron`, `ice`, `lumenite`, `vantrium`, `areite`, `solite` (commonest first; names in `Economy.NAMES`; a save's old `rare` loads as `areite`). `data/yields.json` gives each site a `surface` row (sieved per 10 units) and a `dig` row (deposit weights; a dig pays what the bot banked). A run result with `tutorial: true` is sieved to iron only. The dig sets `GameState.story["lumenite_found"]` when Earth first sees lumenite aboard. `GameState.ore` stays as a per-mission score only; **what the player owns is `Economy`**.

```gdscript
# Economy (owner A)
signal changed
func amount(resource: String) -> int
func inventory() -> Dictionary
func can_afford(cost: Dictionary) -> bool
func spend(cost: Dictionary) -> bool          # all or nothing
func spent() -> int                           # units ever spent this game (GameState.story["spent"])
func earn(amounts: Dictionary) -> void
func reset() -> void; func to_dict() -> Dictionary; func from_dict(d: Dictionary) -> void

# Loadout (owner A): what goes on the next run or dig
signal changed
var chassis: String                           # "scrap_bot" (free, always available) | "prospector" | "hauler" | "pathfinder"
var modules: Array[String]                    # ids from data/modules.json
var consumables: Dictionary                   # id -> count (digs), ids from data/consumables.json
func table(name: String) -> Dictionary        # "chassis" | "modules" | "consumables" (res://data/<name>.json)
func set_chassis(id: String) -> void; func toggle_module(id: String) -> void; func set_consumable(id: String, count: int) -> void
func cost() -> Dictionary                     # what is still to pay: owned chassis, modules and consumables are free (#113)
func stats() -> Dictionary                    # hull, cargo, battery, speed_max, camera_tier, shield, sensors, recall …
func buy() -> bool                            # Economy.spend(cost()), then the loadout is owned (the "garage")
func on_craft_lost() -> void                  # chassis, fitted modules and carried consumables leave the garage; chassis back to the Scrap Bot
func owns(id: String) -> bool                 # chassis or module already paid for
func use_up(used: Dictionary) -> void         # consumables spent on a dig the bot survived (id -> count)
func garage_dict() -> Dictionary; func restore_garage(d: Dictionary) -> void   # saved as `garage`; older saves load with nothing owned

# RunState (owner B): cargo and distance of the run or dig in progress
signal changed; signal banked_cargo(amount: int); signal ended(result: Dictionary)
var active: bool; var kind: String            # "story" | "prospect" | "dig"
var site_id: String; var distance: float
var unbanked: int; var banked: int; var cargo_max: int
func begin(kind: String, site_id: String, cargo_capacity: int) -> void
func scoop(amount: int) -> int                # returns how much fitted
func cargo_full() -> bool
func bank() -> int                            # the hold becomes safe
func add_distance(metres: float) -> void
func finish(reason: String, salvage_share := 1.0) -> Dictionary
    # reason "returned" | "destroyed" | "battery" -> {reason, site_id, kind, distance, banked, lost, salvaged}
    # #142: only "returned" salvages: salvaged = round(unbanked * salvage_share) moves to banked; the rest is lost

# SiteRegistry (owner C data, A hub): prospects and unlock progress on top of GameState.sites
signal prospect_detected(site_id); signal site_unlocked(site_id); signal progress_changed(site_id)
var prospects: Dictionary                     # site id -> {found, progress_m, target_m}
func next_prospect(from_site: String) -> String
func is_found(site_id: String) -> bool
func roll_discovery(from_site: String, run_distance_before: float, run_distance_now: float) -> String
func add_survey_distance(metres: float) -> void
func check_unlocks() -> void                  # opens "ore" (Economy.spent()) and "story" sites; the hub calls it
func requirement_progress(site_id) -> String  # "12 / 20" or ""
func unlock_progress(site_id: String) -> float   # 0..1

# SaveGame (owner A): user://saves/slot_N.json (headless, --autoplay, --capture: user://saves_auto/)
signal saved(slot: int)
const AUTO_SLOT := 1
func has_slot(slot: int) -> bool; func save(slot: int) -> bool; func load_slot(slot: int) -> bool
func autosave() -> bool; func new_game() -> void; func slot_info(slot: int) -> Dictionary
func snapshot() -> Dictionary; func restore(d: Dictionary) -> void
# GameState.story: Dictionary — story flags kept in the save (e.g. "landed", "story_run_done")
```

Rules that every owner must keep:

- **Unbanked cargo is lost** when the craft is destroyed or the battery runs out; banked cargo never is. The mission calls `RunState.finish(reason, salvage_share)` exactly once, then `Loadout.on_craft_lost()` if the craft was lost.
- #142: a surface run passes `Tuning.RUN_RETURN_SALVAGE_SHARE` (0.5), so `return` saves half the hold (pads save all). Only a `destroyed` rover is lost; a flat one is recovered with its chassis and modules. The run's mission result adds `craft_lost: bool` to `finish`'s keys, and the results screen reads it (absent = lost unless `returned`, as for a dig).
- **The player must be told** before the first prospecting run (Houston line), on the loadout screen, and by separate UNBANKED (amber) and BANKED counters in the HUD.
- Banking and returning are commands (`bank`, `return`) and travel with the delay. Driving over an uplink pad banks by itself.
- Scooping, banking and the cargo shown on the HUD follow the usual rule: Mars decides, Earth sees it one delay later.
- Sieving happens on the results screen only: banked regolith × `data/yields.json[site]` × refinery tier → `Economy.earn`. No minigame.
- Discovery: Main calls `SiteRegistry.add_survey_distance` then `roll_discovery` when a prospecting run ends (only `survey` sites are prospects). Numbers are in `Tuning` (`PROSPECT_*`, `SITE_UNLOCK_DISTANCE_M`).
- Every price and stat lives in `res://data/*.json` or `Tuning.gd`.
- Autosave at the hub and after each run or dig (`SaveGame.save(slot)`).

## 12. Link command states and the status light (CB-002 §1.3)

Each command is `sent` (in flight to the craft), then `received` (the craft has it and is executing; confirmation not back), then `confirmed` (a snapshot taken after it arrived is back on Earth, so the picture now includes its effect). `Link.command_states()` lists them oldest first; a confirmed command stays listed for `Tuning.COMMAND_CONFIRMED_SHOW_S`. `Link.command_status()` is the summary for the status square.

HUD colours (to be confirmed with Timothy at the first playtest): white idle, red sent, yellow received, green confirmed. `in_flight_commands()` is unchanged and still lists only commands not yet at the craft, so road markers and existing code keep working.

CB-005: element id `"world"` rings the rect `HUD.teach_focus` (a Callable returning a screen Rect2) gives, for something in the feed; `HUD.clear()` drops it.

`HUD.teach(element_id, text)` pauses the tree (the HUD and Link stop; nothing moves), dims the screen, rings the element and shows Houston's text; Space continues and `teach_done` fires. Missions `await HUD.teach_done`. Under `--autoplay` it continues by itself after a short hold.

## 13. Flow, missions and deep digs (CB-002 §1, §4, §5)

**Flow:** Splash (New Game · Load) → Launch (Earth cutscene with countdown and hold-to-launch, orbit, TMI burn, slow tutorial field with teach beats) → Landing (dust storm, nose camera, manual) → **Hub** (the globe) → Loadout → Surface run (story run once, then endless prospecting) or Deep dig → Results (sieving) → Hub. The globe is no longer a start screen.

**Mission ids and scenes** (each root still extends `Mission` and runs alone):

| id | scene | owner | notes |
|---|---|---|---|
| `launch` | `res://missions/launch/Launch.tscn` | E (new) with B's tutorial field | Always Mk IV. Phases: pad, cutscene, orbit, TMI, tutorial. |
| `landing` | `res://missions/landing/Landing.tscn` | E (new) | Delay `Tuning.LANDING_DELAY` (0.8 s). Commands `tilt`, `throttle`, `cutoff`. result: `outcome: "soft"|"hard"|"crash"`. |
| `run` | `res://missions/run/Run.tscn` | B | `RunState.kind` picks the story run (authored, ~60 s, Solkin encounter on) or an endless prospecting run (chunks, scooping, uplink pads). |
| `dig` | `res://missions/dig/Dig.tscn` | C | Side-on deep dig; replaces top-down Mining on the demo path. |
| `mining` | `res://missions/mining/Mining.tscn` | C | Kept, off the demo path. |

**Deep dig rules** (source of truth: `docs/design/10-deep-dig.png`):

- Side-on grid, tiles `Tuning.DIG_TILE_M` (8 m), strata bands, magma at the bottom. **No live video**: only sonar-mapped tiles are drawn. The displayed bot is from the last ping, with a dashed outline at the estimated position and a dashed cyan preview of the program's path over known tiles.
- **Radio shadow** at `Tuning.RADIO_SHADOW_M` (80 m, deeper with the cable-relay upgrade or a signal buoy): below it no command or upload arrives and the bot runs only its program. Above it the delay is `Tuning.DIG_DELAY` (5 s).
- Digging takes real time per tile by rock hardness and drill tier. "Simulate on mapped area" must never reveal unmapped tiles.
- Cargo follows §11: ore counts when the bot is back at the shaft; a bot lost below the shadow loses its cargo.

**Program JSON additions for digs** (§5 still applies; `Interpreter` gains these):

| op | keys |
|---|---|
| `turn_up`, `turn_down`, `return_to_shaft`, `extract`, `brace` | |
| `drill` | `n` (tiles) |
| `use` | `item` (consumable id) |

Conditions: `gas_ahead`, `hard_rock_ahead`, `ore_here`, `in_danger_zone`, `signal_lost`, `cargo_full`, and two with a number: `{"cond": "depth_gt", "n": 90}`, `{"cond": "battery_lt", "n": 20}`. A block's `cond` may be a string, such a dictionary, or `{"any": [cond, …]}` (true if any is). `else if` is an `if` inside an `else`.

**Demo path (`--demo`, about 3 minutes):** splash → launch cut (~15 s) → TMI and tutorial with one teach beat (~20 s) → landing (~20 s) → hub → surface run with one bank and the unbanked warning (~40 s) → results → deep dig with upload, the blind stretch below 80 m and an echo-probe reveal (~40 s). The soak limit rises to 210 s.

## 14. CB-003 contracts

All bodies below are **stubs** (safe no-ops) unless noted; the workstream that owns the folder fills them in without changing the signatures. `tests/test_cb003_contracts.gd` pins them.

### 14.1 Signal model

`Tuning.FEED_DELAY` (var, default **0**) is the age of the video feed, `f`. `d = Link.delay`. Never hard-code `2 * d`.

| Quantity | Formula |
|---|---|
| `Link.landing_distance(v)` | `v * (d + f)` |
| `HazardDirector.min_warning_lead(d)` | `d + f + 2` |
| Shot lead time (combat) | `d + f + t_flight` |

`FEED_DELAY` is the **only** downlink delay: telemetry and radio, in every mission (`Link.downlink_scale` and `Tuning.DOWNLINK_SCALE` are gone, #144). At 0 the `T−x.x s` tag and the tutorial's true-position outline are hidden. Only commands are late.

Other `Tuning` values: `TACHYON_DELAY` 0.1 s, `EARTH_MISSILE_DELAY` 3.0 (**times** `d`), `ICE_PATCH_MAX_SECONDS` 2.0, `ICE_EXIT_CLEAR_SECONDS` 1.0, `BUILD_COMPLETES_AFTER_RUNS` 1, `GRAPHICS_QUALITY` "low".

### 14.2 Link

```gdscript
func send(cmd: Dictionary, delay_mode := "link") -> int     # "link"|"relay"|"earth"|"tachyon"|"none"; STUB: all travel at d
func set_delay_override(delay_s: float, seconds: float) -> void   # STUB: no-op
```

### 14.3 Autoloads and classes

```gdscript
# Buildings (res://base/Buildings.gd), data/buildings.json
signal building_changed(id: String, tier: int)
func tier(id: String) -> int                  # works: GameState.buildings
func can_build(id: String) -> Dictionary      # {ok, reason}
func build(id: String) -> void
func pending() -> Array[Dictionary]
func complete_pending() -> void               # after each run / dig

# Shipments (res://logistics/Shipments.gd), data/earth_recipes.json
signal shipment_arrived(items: Dictionary)
func send(payload: Dictionary) -> void
func in_transit() -> Array[Dictionary]
func advance() -> void                        # once per run

# StoryDirector (res://autoload/StoryDirector.gd)
signal chapter_started(n: int)
func flag(flag_name: String) -> bool          # works: GameState.story
func set_flag(flag_name: String) -> void      # works
func on_event(event_name: String) -> void     # "run_finished", "building_built", "boss_defeated", …
func next_goal() -> String

# Cutscene (res://cutscenes/Cutscene.gd)
signal cutscene_finished(id: String)
func play(id: String) -> void                 # stub: emits cutscene_finished on the next frame

# Surfaces (class_name, res://mechanics/surfaces/Surfaces.gd)
static func get_modifiers(kind: String) -> Dictionary   # {defer_until_exit: [command types], lane_change_mult, allows_lane_change_on_surface}

# Combat (res://combat/Combat.gd), data/weapons.json
func fire(weapon_id: String, target: Vector3) -> int    # {"type": "fire", weapon, lane, t_target} via Link.send; -1 = nothing sent
func target_marker(weapon_id: String, target: Vector3) -> Dictionary   # {pos: Vector3, eta: float}
# class_name Weapon (Resource): id, source, delay_mode, flight_time, damage, aoe, reload, heat, ammo, charges
# class_name Damageable (Node): hp, weak_windows: Array[Dictionary]; signals damaged(amount), defeated

# Bosses (res://bosses/Bosses.gd)
func readiness(boss_id: String) -> Array[Dictionary]    # [{item, done}]
# class_name BossDef (Resource): id, arena_chunk, phases, patterns, weak_point_cadence

# class_name EnemyDefs (res://enemies/EnemyDefs.gd): placeholder
static func hazard_defs() -> Array[Dictionary]          # HazardDirector hazard_defs

# SiteRegistry additions (stored in GameState.sites[id], so saved)
func telemetry_lost(site_id: String) -> bool
func boss_id(site_id: String) -> String
func set_telemetry_lost(site_id: String, lost: bool, boss := "") -> void
```

### 14.4 State, saves and data

- `GameState`: `buildings` (id → tier), `echo_shards`, `water`, `propellant`, `chapter` (1), `reset_base()`. Story flags stay in `GameState.story`.
- `SaveGame.VERSION` is 3. Version 2 saves load; the new fields take their new-game values.
- `data/buildings.json`, `weapons.json`, `earth_recipes.json` are empty objects for now. CB-003's "`upgrades.json` gains `requires`" is on the real upgrade tables: every entry of `data/chassis.json` and `data/modules.json` has `"requires": {building_id: tier}` (empty = no requirement; not enforced yet).

## 15. Layered deep digs (CB-005)

Source of truth: `docs/change-briefs/CB-005.md`, `docs/design/12-deep-dig-tutorial.png` and `13-deep-dig-layer.png`. This section **replaces** §13's "Deep dig rules" and its `turn_up` / `turn_down` ops once the layered dig merges; until then the side-on dig keeps working. The mission id stays `dig` and the scene stays `res://missions/dig/Dig.tscn`. Nothing here is on the `--demo` path. `tests/test_cb005_contracts.gd` pins the constants and the layer table.

**Model.** A dig is a stack of layers under one rig; each layer is a top-down grid of `Tuning.DIG_LAYER_SIZE` tiles (`Tuning.DIG_TILE_M` each). A cell is `Vector2i(x, y)`, y growing down the screen (south). Headings: `0` north, `1` east, `2` south, `3` west. The shaft is at the same cell on every layer and is the only way between layers. Layer ids are 1-based (`L1` is the top); layer 0 is the surface.

**Layer table:** `data/dig_layers.json` → `{layers: [{id, name, rock, depth_m: [top, bottom], needs, needs_text, ore, caves, programs_only}], sites: {<site_id>: {<layer id>: overrides}}}`. A layer's depth for every rule is `depth_m[0]`; it is below the radio shadow when `depth_m[0] >= Tuning.RADIO_SHADOW_DEPTH` (plus any relay or buoy bonus).

**`DigSite`** (data): `res://levels/digs/<site_id>.json` if authored, else generated from a seed of the site id (the same every visit):

```
{"id", "title", "shaft": [x, y],
 "layers": [{"id": 1, "size": [w, h], "rows": ["....", …],            # one char per tile, see Tile kinds
             "ore": [{"at": [x, y], "res": "lumenite", "units": 3}],
             "caves": [{"name": "…", "cells": [[x, y], …]}]}],
 "program": [...]}                                                     # optional: what --autoplay uploads
```

**Tile kinds** (`kind` strings; the char is for authored `rows`): `open` `.` (cave or tunnel; `dug: true` marks a tunnel), `regolith` `r`, `sandstone` `s`, `basalt` `B` (hard: needs drill tier ≥ 2), `crust` `c`, `magma_margin` `m`, `bedrock` `#` (never drillable; optional), `gas` `G` (explodes if drilled), `unstable` `U` (may cave in unless braced), `shaft` `O`. Ore is an overlay on a tile (`ore: {res, units}`), not a kind.

**`DigState`** (`class_name DigState`, `RefCounted`, in `missions/dig/`; the simulation, no scene or autoload dependencies beyond `Tuning`):

```gdscript
var layer: int                 # 0 = at the surface
var rover_cell: Vector2i
var heading: int
var cargo: Dictionary          # res -> units on board (unbanked; lost with the rover, §11)
var battery: float             # 0..1
var drill_wear: float          # 0..1
func mapped(layer_id: int) -> BitMap
func tile(layer_id: int, cell: Vector2i) -> Dictionary     # {} if not mapped ("never reveal unmapped tiles")
func check(cond) -> bool       # Interpreter world, §5
func act(op) -> bool           # Interpreter world, §5
func advance(dt: float) -> Array[Dictionary]               # events, as DigWorld.advance today
func to_save() -> Dictionary
func from_save(d: Dictionary) -> void
```

Saved per site in `GameState.sites[site_id]["dig"]` (mapped tiles, dug tunnels and taken ore persist between visits; rover, cargo and battery do not). This needs no `SaveGame.VERSION` bump: a save without the key starts a fresh dig.

**`Sonar`** (`class_name Sonar`, `RefCounted`, owned by a `DigState`):

```gdscript
signal cells_mapped(layer: int, cells: Array[Vector2i])
func ping(origin: Vector2i, radius: int) -> Array[Vector2i]    # the newly mapped cells on the current layer
func distance_to_unmapped(layer: int) -> Image                 # FORMAT_R8, one pixel per tile: steps to the nearest unmapped tile (0 = unmapped, capped at 3)
```

Automatic pings every `Tuning.SONAR_PING_INTERVAL`. The fog shader draws mapped tiles at 0.55 / 0.8 / 1.0 for distance 1 / 2 / 3+, and haze on unmapped tiles one or two steps from mapped ground (CB-005 §7).

**`LayerGate`** (`class_name LayerGate`, static):

```gdscript
static func can_enter(layer: int, site_id := "") -> Dictionary    # {ok: bool, reason: String}; reason is the layer's needs_text
static func manual_allowed(layer: int) -> bool                     # false below the radio shadow
```

It reads `Buildings.unlocked(id)` with the layer's `needs`. Unlock ids: `drill_mk2` (Drill Mk II), `cable_relay` (Cable relay), `coolant` (Active cooling; exists, Water Plant tier 3), `autonomy` (the Program tab). **The first three new ids do not exist yet**; lead defaults for `data/buildings.json`, to be added by the dig owner in their PR: `drill_mk2` on Workshop tier 2, `cable_relay` on Comms Array tier 2, `autonomy` on Sensor Mast tier 1. Until the player has `autonomy` the Program tab shows as locked.

**Control.** Manual keys send the same ops through `Link.send` with the normal delay and status lights (§12): `{"type": "dig", "op": "<op>"}` with ops `north`, `east`, `south`, `west` (move one tile, drilling if the tile is rock the drill can cut), `drill`, `extract`, `lift` with `to: <layer>`, plus `abort` and `retreat`. Below the shadow nothing sent arrives; only the uploaded program runs. Delay: `Tuning.DIG_TUTORIAL_DELAY` in the L1 cave tutorial, `Tuning.DIG_DELAY` otherwise.

**Program JSON for layered digs** (§5 and §13's dig additions still apply, with these changes):

| op | keys |
|---|---|
| `go_to_shaft` | (replaces `return_to_shaft`, which stays accepted as an alias) |
| `lift_to` | `n` (layer; 0 = surface). Only acts at the shaft; fails (blocked) if `LayerGate` refuses |
| ~~`turn_up`, `turn_down`~~ | removed; a program containing them is rejected by the editor and treated as blocked by the interpreter |

New conditions: `wall_unmapped_ahead`, and `{"cond": "on_layer", "n": 2}`. `hard_rock_ahead` and `gas_ahead` are unchanged; `depth_gt` now compares the layer's `depth_m[0]`. Keep `Interpreter` and the block editor free of dig-specific assumptions (CB-004 §6 reuses them for fighting robots): new ops and conds reach the world only through `act` / `check`.

**Map age [CONFIRM].** The sonar map is downlink telemetry and follows `Tuning.FEED_DELAY` (§14.1). At the default 0 there is no ghost box or `T−x.x s` tag, and tutorial beat 2 reads "your commands arrive late".

**HUD (D).** The dig HUD is laid out as CB-005 §7 over the map: link block top-left, layer stack with lock states and the radio-shadow line on the left, site and layer title top-centre, objective top-right, Manual / Program panel on the right, tile key at the bottom. The dig scene gives the HUD plain data, no node references:

```gdscript
# emitted by the Dig mission
signal dig_hud_changed(state: Dictionary)
# {site_title, layer, layers: [{id, name, depth_m, explored: 0..1, locked: bool, reason}], shadow_m,
#  mode: "manual"|"program", program_locked: bool, battery, cargo, cargo_max, drill_tier, counts: {res: n}}
```

**`AutoDig`** (`class_name AutoDig`, static, `missions/dig/`): `start(program: Array, site_id)` (call it while the dig's `RunState` is still active, so that dig ending does not count), `stop(site_id)`, `status(site_id) -> {running, repeating, trips, last: {res: n}, lost}`, `resolve_after_run() -> Array` (Main calls it when a run or dig ends), `take_reports()` (the hub). One trip at full yield; with unlock `auto_dig` (Workshop tier 3) it repeats after every mission at `Tuning.AUTODIG_YIELD_MULT` until stopped, lost or a trip brings nothing home. State in `GameState.sites[id]["auto"]`, dug site in `["dig"]`.

**Not scheduled** (cut first): the dig showcase, L5 content, bedrock, live hazards on digs.

