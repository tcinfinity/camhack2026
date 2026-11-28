extends Node
## Every gameplay number lives here. Owner: A (anyone may ADD constants for their
## own area in their own section; do not edit another section).

# --- Link -------------------------------------------------------------------
const SNAPSHOT_HZ := 10.0
const BANDWIDTH_BYTES_PER_S := 400.0  # program upload: transit = delay + size / this

# --- Feed / FX --------------------------------------------------------------
const FEED_SIZE := Vector2i(320, 180)
const MARS_FOG_BEGIN := 10.0  # metres; MarsEnvironment defaults
const MARS_FOG_END := 110.0
const GLITCH_INTERVAL_MIN := 6.0
const GLITCH_INTERVAL_MAX := 15.0
const GLITCH_DURATION_MIN := 0.1
const GLITCH_DURATION_MAX := 0.4
const GLITCH_HAZARD_GUARD := 1.0

# --- HUD --------------------------------------------------------------------
const NOTIFY_SLIDE_S := 0.2
const NOTIFY_MAX := 3

# --- Shared -----------------------------------------------------------------
const HULL_MAX := 3

# --- Launch (B) -------------------------------------------------------------
const LAUNCH_DELAY_CLIMB := 0.3
const LAUNCH_DELAY_FIELD := 0.6

# --- Run (B) ----------------------------------------------------------------
const RUN_DELAY_START := 1.5
const RUN_DELAY_END := 2.5
const RUN_LANES := 3
const RUN_SLOPE_UP_MULT := 0.8
const RUN_SLOPE_DOWN_MULT := 1.25

# --- Mining (C) -------------------------------------------------------------
const MINING_DELAY := 5.0
const MINING_STEP_S := 0.5
const MINING_BLACKOUT_AT := 40.0
const MINING_BLACKOUT_WARN := 10.0
const MINING_BLACKOUT_DURATION := 30.0


## Picks the demo value when the game runs with --demo.
func pick(normal: Variant, demo: Variant) -> Variant:
	return demo if GameState.demo_mode else normal
