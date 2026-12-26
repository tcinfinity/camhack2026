extends Node
## Every gameplay number lives here. Owner: A (anyone may ADD constants for their
## own area in their own section; do not edit another section).

# --- Link -------------------------------------------------------------------
const SNAPSHOT_HZ := 10.0
const BANDWIDTH_BYTES_PER_S := 400.0  # program upload: transit = delay + size / this
## CB-003 §0: age of the video feed in seconds, the ONE source of the downlink
## delay for every mission (telemetry and radio). 0 = live video: only commands
## are late. Landing distances and warning leads use d + FEED_DELAY.
var FEED_DELAY := 0.0
const TACHYON_DELAY := 0.1        # CB-003 §4.2: Tachyon lance, seconds
const EARTH_MISSILE_DELAY := 3.0  # CB-003 §4.2: times Link.delay
const ICE_PATCH_MAX_SECONDS := 2.0    # CB-003 §2.2
const ICE_EXIT_CLEAR_SECONDS := 1.0
const BUILD_COMPLETES_AFTER_RUNS := 0  # 0 = instant (playtest 2026-11-29)
const GRAPHICS_QUALITY := "low"        # CB-003 §8: "low" | "high" | "ultra"

# --- Camera tiers (CB-001 §1; owner A) ----------------------------------------
## Index = tier - 1. size (0,0) means the window size. Worker A owns the numbers.
## Camera tiers (CB-001 §1). Keys: name, label (HUD badge), size (Vector2i;
## (0,0) = native, the feed rect in window pixels), linear (upscale filter),
## levels (colour levels per channel), dither (Bayer strength), grain (film
## grain), scanlines, aa ("" | "fxaa" | "msaa2"), volumetric, ssao, glow (glow
## intensity), lighting ("flat" = the original rig | "sun" = the CB-001 low
## sun), shadows, sun_scatter (volumetric light shafts strength),
## glitch_rate (multiplies how often glitches fire). Mk I is the
## original PS1 feed exactly (docs/design/01, 04). Owner: A.
const CAMERA_TIERS: Array[Dictionary] = [
	{"name": "MK I", "label": "320×180 · 15-BIT", "size": Vector2i(320, 180), "linear": false,
		"levels": 32.0, "dither": 2.0, "grain": 0.0, "scanlines": 0.025, "aa": "",
		"volumetric": false, "ssao": false, "glow": 0.6, "lighting": "flat", "shadows": false,
		"sun_scatter": 0.0, "glitch_rate": 1.0},
	{"name": "MK II", "label": "400×225 · 15-BIT", "size": Vector2i(400, 225), "linear": false,
		"levels": 32.0, "dither": 0.8, "grain": 0.0, "scanlines": 0.012, "aa": "",
		"volumetric": true, "ssao": true, "glow": 0.8, "lighting": "sun", "shadows": true,
		"sun_scatter": 0.6, "glitch_rate": 0.6},
	{"name": "MK III", "label": "800×450 · FULL COLOUR", "size": Vector2i(800, 450), "linear": true,
		"levels": 256.0, "dither": 0.0, "grain": 0.035, "scanlines": 0.0, "aa": "fxaa",
		"volumetric": true, "ssao": true, "glow": 0.9, "lighting": "sun", "shadows": true,
		"sun_scatter": 1.0, "glitch_rate": 0.3},
	{"name": "MK IV", "label": "NATIVE · HDR", "size": Vector2i(0, 0), "linear": true,
		"levels": 256.0, "dither": 0.0, "grain": 0.0, "scanlines": 0.0, "aa": "msaa2",
		"volumetric": true, "ssao": true, "glow": 1.0, "lighting": "sun", "shadows": true,
		"sun_scatter": 1.0, "glitch_rate": 0.1},
]
## Tier each mission starts on (Mission sets it on entering the tree). Run upgrades
## itself to Mk II part-way (Worker B). F8 cycles tiers while playing.
## CB-002: Earth footage is always full quality; tiers apply to the Mars feed only.
const CAMERA_TIER_START := {"launch": 4, "landing": 2, "run": 1, "mining": 2, "dig": 2}

# --- Economy, runs and sites (CB-002; owners A, B, C) --------------------------
const BANK_PAD_EVERY_MIN_M := 300.0   # uplink pads on prospecting runs
const BANK_PAD_EVERY_MAX_M := 500.0
const PROSPECT_THRESHOLD_M := 2000.0  # distance in ONE run before discovery rolls start
const PROSPECT_ROLL_EVERY_M := 100.0
const PROSPECT_CHANCE_STEP := 0.08    # chance grows by this per roll
const PROSPECT_PITY := 1.5            # found for certain by threshold x this
const SITE_UNLOCK_DISTANCE_M := 3000.0  # total surveyed distance to unlock a found prospect
const DIG_TILE_M := 8.0
const DIG_DELAY := 5.0
const LANDING_DELAY := 0.8            # relay through the orbiter
const COMMAND_CONFIRMED_SHOW_S := 1.5 # how long a confirmed command stays listed (green)
const COMMAND_STEP_MIN_S := 0.6     # status light: each colour shows at least this long

# --- Feed / FX --------------------------------------------------------------
const FEED_SIZE := Vector2i(320, 180)
const MARS_FOG_BEGIN := 40.0  # metres; MarsEnvironment defaults (clear air: see far)
const MARS_FOG_END := 320.0
const GLITCH_INTERVAL_MIN := 6.0
const GLITCH_INTERVAL_MAX := 15.0
const GLITCH_DURATION_MIN := 0.1
const GLITCH_DURATION_MAX := 0.4
const GLITCH_HAZARD_GUARD := 1.0

# --- HUD pause-and-teach (D) ---------------------------------------------------
const TEACH_AUTOPLAY_S := 1.5  # --autoplay: a beat continues by itself after this
const TEACH_MIN_S := 0.35      # a Space pressed sooner than this is ignored

# --- HUD (D) -------------------------------------------------------------------
## Deep-dig program editor, right side (HUD space, 1600x900; design 10). The HUD
## keeps clear of it; Dig should lay its editor out with the same width.
const HUD_DIG_EDITOR_WIDTH := 620.0

# --- Loadout and results screens (D) -------------------------------------------
const LOADOUT_CONSUMABLE_SLOTS := 3
const LOADOUT_DRIVE_S_PER_BATTERY := 1.0  # "battery" stat -> seconds, for the estimate
const LOADOUT_AUTO_S := 2.5               # --autoplay: the screen presses Launch
const LOST_AUTO_CONTINUE_S := 2.5         # --autoplay: on the "Rover lost" page this long
const LOST_PRESS_GUARD_S := 0.8           # a Space meant for the rover does not dismiss it
const BANKED_TIP_S := 0.7                 # "Back safe": the rear box tips...
const BANKED_POUR_S := 2.6                # ...pours...
const BANKED_SETTLE_S := 0.7              # ...and settles; then the rover turns
const BANKED_AUTO_CONTINUE_S := 2.2       # --autoplay: on the turntable this long
const BANKED_BEADS_MAX := 320
const BANKED_BOUNCE_S := 0.36             # a landed piece's hops, dying away
const BANKED_DING_GAP_S := 0.07           # the closest two counter dings come

# --- Flow / story (A) --------------------------------------------------------
const CARD_LINE_REVEAL_S := 0.7       # story card lines appear one by one
const CARD_AUTO_CONTINUE_DEMO_S := 6.0  # --demo: cards continue by themselves
const INTRO_CARD_S := 5.0             # intro title card when there is no video
const INTRO_CARD_DEMO_S := 2.5
const SPLASH_AUTO_S := 3.2            # --autoplay: New Game after this long on the splash
const GLOBE_AUTO_SELECT_S := 2.0      # --autoplay: the globe opens Deep Canyon's briefing...
const GLOBE_AUTO_LAUNCH_S := 1.8      # ...and launches it this much later
const GLOBE_DEMO_SITE := "deep_canyon"  # the playable site (CB-001 §5.2 demo scope)
const PROSPECT_DEMO_END_S := 45.0     # --autoplay: a prospect run still going then returns
## Houston's radio filter (RadioFilter), 0..1 by mission id; "menu" = hub and
## cards. Above 0.5 the link also drops out now and then.
const RADIO_STRENGTH := {"menu": 0.2, "launch": 0.2, "landing": 0.75, "run": 0.8,
		"mining": 0.85, "dig": 1.0}
## Countdown numbers: the word takes this long; the rest of the clip is silence
## the next line may start over.
const VOICE_COUNT_LINES: Array[String] = ["radio:launch_e_t5", "radio:launch_e_t4"]
const VOICE_COUNT_WORD_S := 0.9
## The mix: voices are lifted (limited) and the music drops while one speaks.
const NARRATOR_GAIN_DB := 10.0  # Timothy, at the pitch: the narrator was too soft to hear
const HOUSTON_GAIN_DB := 7.0
const SFX_DB := -9.0  # one-shot beeps (alarm, packet, chime...): they were too loud
const MUSIC_DUCK_DB := 10.0
const MUSIC_DUCK_IN_S := 0.25
const MUSIC_DUCK_OUT_S := 0.9
const MUSIC_FADE_S := 1.5            # one track out as the next comes in

# --- HUD --------------------------------------------------------------------
const NOTIFY_SLIDE_S := 0.2
const NOTIFY_MAX := 3

# --- Shared -----------------------------------------------------------------
const HULL_MAX := 3

# --- Launch (B) -------------------------------------------------------------
const LAUNCH_DELAY_CLIMB := 0.2        # CB-002: the tutorial ramps 0.2 -> 1.0 s through the field
const LAUNCH_DELAY_FIELD := 1.0        # delay at the end of the field
const LAUNCH_FIELD_RAMP_SHARE := 0.85  # the delay reaches it this far through the field
const LAUNCH_THROTTLE_FILL_S := 1.8    # holding Space fills the throttle from 0 to 1 in this time
const LAUNCH_GREEN_MIN := 0.68         # release between these to lift off
const LAUNCH_GREEN_MAX := 0.86
const LAUNCH_GREEN_GRACE := 0.03       # a release this far outside the drawn band still lifts off
const LAUNCH_PITCH_S := 2.5            # after liftoff the rocket pitches over and the camera moves behind
const LAUNCH_CLIMB_S := 12.0           # climb out (debris, delay 0 -> 0.3)
const LAUNCH_CLIMB_DEMO_S := 2.0
const LAUNCH_FIELD_S := 90.0           # asteroid field (delay 0.2 -> 1.0)
const LAUNCH_FIELD_DEMO_S := 24.0      # 14 s guided + 10 s blind: the 3 minute demo slot
const LAUNCH_BLIND_S := 15.0           # the field's last stretch: no crosshair, harder and faster
const LAUNCH_BLIND_DEMO_S := 10.0
const LAUNCH_MARS_APPROACH_S := 30.0   # the last part of the field: Houston calls Mars, Mars grows
const LAUNCH_MARS_APPROACH_DEMO_S := 11.0   # both start before the blind stretch
const LAUNCH_SCENERY_ROCKS := 70        # distant rocks per scenery segment (never in the steering box)
const LAUNCH_SCENERY_CLEAR_M := 22.0    # ... at least this far from the flight axis
const LAUNCH_DUST := 220                # dust motes per segment
const LAUNCH_BOX := Vector2(6.0, 3.5)  # the rocket moves within +-x, +-y
const LAUNCH_STEER_SPEED := 8.0        # m/s
const LAUNCH_STEER_ACCEL := 30.0       # m/s^2
const LAUNCH_CAM_FOLLOW := 0.9         # share of the rocket's offset the chase camera follows (keeps it seen from behind)
const LAUNCH_CAM_BACK := 8.5
const LAUNCH_CAM_UP := 1.6
const LAUNCH_ALTITUDE_ACCEL := 9.0     # m/s^2 the ground drops away after liftoff
const LAUNCH_TAG_BELOW_M := 1.4        # telemetry tag anchor this far below the rocket (clear of the flame)
const LAUNCH_TAG_SIDE_M := 1.9         # ... and this far to its side while it stands on the pad
const LAUNCH_ROCKET_RADIUS := 0.6      # hit radius of the rocket seen from behind
const LAUNCH_SPAWN_Z := 65.0           # rocks appear this far ahead and fly at the camera
const LAUNCH_ROCK_SPEED := 13.0        # m/s towards the rocket (5 s from spawn; CB-002: half speed)
const LAUNCH_DEBRIS_EVERY := 2.6       # seconds between debris pieces in the climb
const LAUNCH_ASTEROID_EVERY := 2.6     # seconds between asteroids in the gentle first stretch
const LAUNCH_ASTEROID_EVERY_PEAK := 1.6   # ... and in the rush
const LAUNCH_ASTEROID_EVERY_BLIND := 1.35  # ... closing to this by the end of the blind stretch
const LAUNCH_ROCK_SPEED_BLIND := 15.0     # rocks spawned then are this fast by the end
const LAUNCH_TRIO_AT := 0.75               # share of the blind stretch from which rocks come in threes
const LAUNCH_RAMP_S := Vector2(40.0, 58.0)   # field seconds: gentle until x, the rush from y
const LAUNCH_RAMP_DEMO_S := Vector2(5.5, 9.0)
const LAUNCH_PAIR_AT := 0.6            # share of the ramp from which rocks come two at a time
const LAUNCH_PAIR_GAP_M := 4.5         # ... at least this far apart, so there is room between them
const LAUNCH_RETICLE_FLICKER_S := 2.0      # the crosshair flickers this long, then is off
const LAUNCH_RETICLE_FLICKER_HZ := 7.0
const LAUNCH_RETICLE_RADIUS := 0.75      # targeting crosshair, metres
const LAUNCH_RETICLE_INSIDE_M := 0.5     # the ship counts as inside it this close
const LAUNCH_RETICLE_GREEN_S := 1.0      # ... and it stays green this long once at rest
const LAUNCH_RETICLE_LOOK_S := 4.0       # red for rocks arriving within this
const LAUNCH_MOVE_NOW_MARGIN_S := 0.3     # "move now" pauses this long before the last moment to steer
const LAUNCH_EASY_ROCK_M := 75.0       # the tutorial's easy asteroid starts this far out (5.8 s)
const LAUNCH_EASY_ROCK_SIZE := 1.4
const LAUNCH_EASY_ROCK_CALM_S := 6.0   # random asteroids start this long after it appears
const LAUNCH_AIM_SHARE := 0.35         # share of rocks aimed near the TRUE rocket
const LAUNCH_AIM_SPREAD := 2.2         # metres of scatter around that aim point
const LAUNCH_DEBRIS_SIZE := Vector2(0.8, 1.3)
const LAUNCH_ASTEROID_SIZE := Vector2(1.2, 2.2)
const LAUNCH_PREDICTOR_OFF_BEFORE := 10.0   # radio line this long before the field ends
const LAUNCH_PREDICTOR_OFF_BEFORE_DEMO := 5.0
const LAUNCH_RESTART_S := 2.0          # banner time before a checkpoint restart
const LAUNCH_SHAKE_S := 0.35
const LAUNCH_GLITCH_NEAR_M := 2.0      # rocks passing this close to the displayed rocket block glitches
const LAUNCH_SHAKE_M := 0.3
const ARRIVAL_TEACH_AT_S := 1.0       # pause to explain the burn, once the display is up
const ARRIVAL_TEACH_LAYER := 21       # the gauge sits above the teach dim (layer 20)

# --- Earth launch and landing (E) ------------------------------------------
const EARTH_COUNT_S := 20.0          # the countdown starts at T-minus this
const EARTH_COUNT_DEMO_S := 9.8      # room for the pad line before "Five"
const EARTH_PROMPT_AT_S := 10.0      # "Hold SPACE to launch" from T-minus this
const EARTH_IGNITION_AT_S := 3.0     # engines light; the count holds here until SPACE is held
const EARTH_RECYCLE_S := 6.0         # SPACE let go during ignition: back to T-minus this
const EARTH_ENGINE_SPOOL_S := 2.2    # ignition to full thrust
const EARTH_ACCEL := 3.2             # m/s^2 after liftoff
const EARTH_ACCEL_DEMO := 7.0        # the demo clears the tower sooner
# Seconds after liftoff of each event of the cut to orbit. "high": cut from the
# pad to the high cameras; "upper": second camera on the second stage; "end": the
# cut stops and the trans-Mars injection prompt shows.
const EARTH_BEATS := {"tower": 4.0, "roll": 7.0, "high": 10.0, "maxq": 14.0, "meco": 21.0,
		"sep": 23.0, "ses": 25.5, "upper": 29.0, "seco": 38.0, "orbit": 41.0, "end": 48.0}
const EARTH_BEATS_DEMO := {"tower": 2.4, "roll": 1.8, "high": 3.0, "maxq": 3.4, "meco": 4.0,
		"sep": 4.4, "ses": 4.8, "upper": 5.2, "seco": 6.0, "orbit": 6.4, "end": 7.2}
# Trans-Mars injection: SPACE burns; the gauge is a share of the planned speed.
const EARTH_TMI_BURN_S := 7.0         # holding SPACE to reach the planned speed (1.0)
const EARTH_TMI_BURN_DEMO_S := 2.5
const EARTH_TMI_GREEN := Vector2(0.92, 1.08)  # release in here
const EARTH_TMI_MAX := 1.2            # the computer cuts the engine here
const EARTH_TMI_COAST_S := 4.0        # watching the Earth fall away
const EARTH_TMI_COAST_DEMO_S := 1.0
const EARTH_TRANSIT_S := 3.5          # the "in transit" card before the field
const EARTH_TRANSIT_DEMO_S := 1.2
const EARTH_DISSOLVE_S := 1.2         # cross-dissolve between camera shots
const EARTH_DISSOLVE_DEMO_S := 0.6
const EARTH_TMI_FADE_S := 2.0         # the burn display fades in this slowly
const EARTH_TMI_FADE_DEMO_S := 1.0
## Mission-elapsed seconds at each cut: high cameras, staging, second stage,
## orbit, the burn (some orbits later) and the transit (96 days).
const EARTH_MET := {"climb": 65.0, "staging": 160.0, "upper": 330.0, "orbit": 530.0,
		"tmi": 9660.0, "transit": 8294400.0}
const FIELD_QUALITY := Vector2(0.7, 0.35)  # camera quality entering and leaving the field
# Mars arrival: trim the periapsis into the capture corridor, then burn into orbit.
const ARRIVAL_DELAY := 1.5            # s
const ARRIVAL_PERIAPSIS_KM := 620.0   # where the field leaves it
const ARRIVAL_TARGET_KM := 300.0
const ARRIVAL_CORRIDOR_KM := 60.0     # either side of the target
const ARRIVAL_TRIM_KM_S := 100.0      # km of periapsis per second of thrust
const ARRIVAL_TRIM_S := 14.0          # the window before the insertion burn
const ARRIVAL_TRIM_DEMO_S := 5.0
const ARRIVAL_FLIP_S := 6.0           # end over end on the jets, engine first
const ARRIVAL_FLIP_DEMO_S := 2.6
const ARRIVAL_BURN_S := 5.0
const ARRIVAL_BURN_DEMO_S := 3.0
const ARRIVAL_ORBIT_S := 6.0          # settle on the jets while the orbit closes
const ARRIVAL_ORBIT_DEMO_S := 3.4
const ARRIVAL_CALL_S := 3.0           # "Captured", this far into the orbit part
const ARRIVAL_CALL_DEMO_S := 0.5      # ... early enough to be heard out
const ARRIVAL_CLOSED := 0.62          # share of the orbit part at which the line closes
## Mission-elapsed seconds on the clock in each part (about 203 days out).
const ARRIVAL_MET := {"approach": 17560800.0, "flip": 17567400.0, "burn": 17568000.0, "orbit": 17571600.0}
const MARS_QUALITY := 0.3             # camera quality at Mars
# Entry cutscene and "prepare for landing", before the landing controls.
const ENTRY_S := 8.0
const ENTRY_DEMO_S := 2.0
const ENTRY_PREPARE_S := 4.0
const ENTRY_PREPARE_DEMO_S := 1.5
const LANDING_QUALITY := 0.55         # camera quality on the way down
const EARTH_SHAKE_M := 0.5           # camera shake at full thrust on the pad
const EARTH_FADE_IN_S := 0.6         # the tutorial fades in after the Earth part

# Mars dust-storm landing (CB-002 §1.4). Metres, seconds, radians.
# The flight itself, in two sets: normal play, with time to react through the
# delay, and the shorter --demo descent (Landing picks one). Both hover at ~46 %.
#   start_alt m, start_descent m/s down, start_level throttle, start_drift m/s
#   gravity / thrust m/s^2, level_rate throttle share per second held
#   fuel_s seconds of full throttle, tilt_rate rad/s while WASD is held
#   self_level 1/s the tilt bleeds off, tilt_accel sideways m/s^2 per sin(tilt)
#   drag 1/s on the drift, wind m/s^2 of the strongest gust
#   gust_kick rad/s it rolls the lander as it hits (for LANDING_GUST_KICK_S)
#   gust_first_s, gust_period, gust_react_s: seconds left to choose after both delays
const LANDING_FLIGHT := {"start_alt": 110.0, "start_descent": 3.0, "start_level": 0.4,
	"start_drift": Vector2(0.5, -0.3), "gravity": 2.6, "thrust": 5.6, "level_rate": 0.5,
	"fuel_s": 22.0, "tilt_rate": 0.3, "self_level": 0.35, "tilt_accel": 3.0, "drag": 0.12,
	"wind": 0.45, "gust_kick": 0.17, "gust_first_s": 4.0, "gust_period": 7.0, "gust_react_s": 2.5}
const LANDING_FLIGHT_DEMO := {"start_alt": 65.0, "start_descent": 6.0, "start_level": 0.3,
	"start_drift": Vector2(0.9, -0.5), "gravity": 3.71, "thrust": 8.0, "level_rate": 0.6,
	"fuel_s": 9.0, "tilt_rate": 0.3, "self_level": 0.12, "tilt_accel": 3.7, "drag": 0.03,
	"wind": 0.55, "gust_kick": 0.22, "gust_first_s": 2.5, "gust_period": 4.0, "gust_react_s": 1.5}
const LANDING_TILT_MAX := 0.42        # 24 deg
# Gusts: one every period, each from a new side, announced WARN seconds ahead.
# Each shoves the lander sideways and rolls it over for the first KICK seconds.
const LANDING_GUST_WARN_S := 1.8     # at least this ahead
const LANDING_GUST_RAMP_S := 0.4
const LANDING_GUST_KICK_S := 1.1
const LANDING_PAD_M := 14.0           # touch down this close to the pad's centre for "soft"
const LANDING_PAD_CRASH_M := 45.0     # past this it is rocks
# Touchdown limits: [descent m/s, drift m/s, tilt rad]. Beyond "hard" is a crash.
const LANDING_SOFT := Vector3(4.5, 2.4, 0.23)
const LANDING_HARD := Vector3(8.0, 5.5, 0.41)
const LANDING_HARD_DAMAGE := 1        # hull lost in a hard landing
const LANDING_OUTCOME_S := 5.5        # the result on screen (and heard) before moving on
const LANDING_OUTCOME_DEMO_S := 4.5
const LANDING_RETRY_S := 3.0          # banner after a crash, then from the descent start
const LANDING_SKIP_AFTER := 2         # failed landings in a game before the crash screen offers a skip
const LANDING_SKIP_GUARD_S := 1.0     # keys pressed this soon after the crash were meant for the lander

# Chase finale (CB-004, missions/chase/). Distances are metres of road.
const CHASE_VARIANT := "encounter"     # "encounter" (it comes from ahead) | "pursuit" (from behind)
const CHASE_SECONDS := 38.0            # then the rover has "escaped" (not while a missile is in the air)
const CHASE_DELAY := 0.8               # d for lane changes and jumps
const CHASE_MISSILE_LEAD := 9.0        # boss 1: call it well in advance. Placing the marker to the blast: Earth link plus flight
const CHASE_MISSILES := 3
const CHASE_HITS_TO_DESTROY := 2       # the first real hit only hurts it
const CHASE_GAP_M := 12.0              # the pursuer's usual distance behind the rover
const CHASE_RAM_GAP_M := 3.0           # closer than this it rams, then drops back
const CHASE_GAP_RECOVER_MPS := 0.8     # it drops back this fast after closing
const CHASE_GAIN_MPS := 0.4            # at cruising speed it creeps in this fast (twice, slower)
const CHASE_DROP_MPS := 1.0            # at top speed the rover wins it back this fast
const CHASE_MIN_GAP_M := 7.0           # it creeps no closer than this
const CHASE_SPEED_PROMPT_M := 1.5      # gained this much: "press W"
const CHASE_CHARGE_MPS := 3.0          # no missiles left: it closes this fast and catches the rover
const CHASE_HAZARD_CLOSE_M := 5.0      # a hazard hit lets it close this much ...
const CHASE_HAZARD_SPEED := 7.0        # ... and drops the rover to this speed (m/s)
const CHASE_MISS_CLOSE_M := 4.0        # a missed missile lets it close this much
const CHASE_FOLLOW_LAG_S := 1.2        # it takes the rover's lane this much later
const CHASE_BLAST_HALF_M := 16.0       # half the marked stretch of lane; longer than the gap
const CHASE_END_HOLD_S := 3.0          # a lost chase: the outcome on screen before finished()
# The kill: a beat, then the rover zooms off up a cleared road, camera held.
const CHASE_OFF_BEAT_S := 0.6
const CHASE_OFF_S := 4.0
const CHASE_OFF_DEMO_S := 2.8
const CHASE_OFF_M := 170.0             # this far up the road, into the haze
const CHASE_TRACK_LOOPS := 4           # of levels/chase/chase_loop.json: more than a run can drive
# The "encounter" variant: it walks up from ahead, the rover stops, it charges, the rover flees.
const CHASE_ENC_APPEAR_M := 81.0       # it appears this far ahead
const CHASE_ENC_WALK_MPS := 2.0
const CHASE_ENC_RUN_MPS := 6.0         # its charge: slow enough to read the run cycle
const CHASE_ENC_APPROACH_S := 3.0      # driving on before Earth stops the rover
const CHASE_ENC_STOP_S := 2.0          # from cruising speed to a stop
const CHASE_ENC_LOOK_S := 2.8          # stopped, the camera up for a better look
const CHASE_ENC_CLOSE_M := 3.0         # it charges to this far ahead, then the turn
const CHASE_ENC_SECONDS := 32.0        # of chase once turned, then it has "escaped"
const CHASE_ENC_GAP_M := 15.0          # behind the rover after the turn (low on screen)
const CHASE_ENC_FLOOR_M := 5.0         # never closer while missiles remain

# --- Combat (WS-2) ----------------------------------------------------------
const RELAY_DELAY_MULT := 0.6    # CB-003 §4.2: orbital laser, times Link.delay

# --- Run (B) ----------------------------------------------------------------
const RUN_DELAY_START := 1.0          # playtest (Timothy): 1.5 -> 2.5 s was too hard
const RUN_DELAY_END := 1.6
## Lanes on the road. A surface run sets it (RunDifficulty.lanes); every other
## mission starts at RUN_LANES_BASE (Mission._enter_tree).
var RUN_LANES := RUN_LANES_BASE
const RUN_LANES_BASE := 3
const RUN_LANES_WIDE := 5
const RUN_WIDE_FROM_LEVEL := 5         # RunDifficulty level from which the road is wide
const RUN_WIDE_REACH := 2              # ... and a free lane is never further than this many lanes
const RUN_WIDE_PATCH_BESIDE := 0.5     # ... rich soil lies in the inner lane of its side this often
const RUN_SLOPE_UP_MULT := 0.8
const RUN_SLOPE_DOWN_MULT := 1.25
const RUN_LANE_WIDTH := 3.0            # metres between lane centres
const RUN_SPEEDS: Array[float] = [8.0, 12.0, 16.0]  # m/s for each speed step
const RUN_START_STEP := 1
const RUN_ACCEL := 8.0                 # m/s^2 towards the speed of the current step
const RUN_LANE_CHANGE_S := 0.25        # seconds to cross one lane
const RUN_JUMP_S := 0.7                # seconds in the air
const RUN_JUMP_HEIGHT := 1.6
const RUN_LENGTH_M := 900.0            # about 75 s at the middle speed
const RUN_LENGTH_DEMO_M := 480.0       # about 40 s at the middle speed
const RUN_CAM_HEIGHT := 4.2            # camera above the displayed rover
const RUN_CAM_BACK := 7.5              # camera behind the displayed rover
const RUN_CAM_LOOK_AHEAD := 14.0       # the camera aims at the road this far ahead
const RUN_CAM_LANE_FOLLOW := 0.35      # share of the rover's sideways offset the camera follows ...
const RUN_CAM_LANE_FOLLOW_WIDE := 0.62 # ... on five lanes: the outer ones stay clear of the HUD
const RUN_CAM_FOV := 62.0
const RUN_SLOPE_EPS := 0.005           # grades smaller than this count as flat
const RUN_SLOPE_WARN_S := 2.0          # slope notification this long before a crest or dip
const RUN_SLOPE_ICON_FULL := 0.2       # grade shown as a full tilt on the HUD slope icon
const RUN_PITCH_FOLLOW := 6.0          # 1/s, how fast the drawn rover tilts to the slope
const RUN_MARKER_STEP_S := 1.0 / 30.0  # marker prediction step
const RUN_MARKER_FADE_M := 9.0         # markers fade over these metres ...
const RUN_MARKER_GONE_M := 5.0         # ... and are gone this far before the rover (never over its mast)
const RUN_BUMP_M := 0.08               # road bumps, metres either way (visual only)
const RUN_WHEEL_X := 1.0               # wheel lines (tyre ruts) this far either side of a lane centre
const RUN_BUMP_TILT := 1.0             # share of the bump slope the drawn rover pitches/rolls with
const RUN_BUMP_CAM := 0.35             # share of the bump height the camera bobs with
const RUN_DUNE_M := 2.2               # dune height beside the road
const RUN_DUNE_FROM_X := 9.0           # dunes rise from this far out (flat strip for crates, Solkin)
const RUN_WALL_X := 52.0               # canyon walls start about this far out ...
const RUN_WALL_WANDER_M := 10.0        # ... wandering in and out by this much
const RUN_WALL_RISE := 0.9             # metres of height per metre out
const RUN_TERRACE_M := 4.0             # terrace step height
const RUN_WALL_MAX_M := 36.0
const RUN_STRATA_M := 1.6              # height of one rock band on the walls
const RUN_CAMERA_UPGRADE_AT := 170.0   # the camera goes Mk I -> Mk II when the displayed rover passes this
const RUN_CAMERA_UPGRADE_TIER := 2
# CB-002 endless prospecting runs
const RUN_TIER_M := 400.0              # a harder chunk pool every this far (three tiers)
const RUN_CHUNK_EDGE_M := 15.0         # road hazards stay this far from chunk joints
const RUN_HEIGHT_LIMIT_M := 8.0        # slopes flip to keep the road near its start height
const RUN_SPEED_GROWTH_PER_KM := 0.12  # speed multiplier grows by this per km
const RUN_SPEED_MULT_MAX := 1.35
const RUN_RELAY_DELAY := true          # delay grows with distance from the relay
const RUN_RELAY_DELAY_PER_KM := 0.3
const RUN_RELAY_DELAY_MAX := 2.0
const RUN_AHEAD_M := 300.0             # the road is generated this far ahead of the TRUE rover
const RUN_BEHIND_M := 60.0             # and freed this far behind the displayed one
const RUN_DELAY_UPDATE_S := 2.0        # the delay follows the distance this often
const RUN_DEMO_SEED := 11              # --demo prospecting always drives the same road
const RUN_DEMO_PAD_M := 220.0          # --demo: the first uplink pad comes this soon
const RUN_DEMO_BANK_BEFORE_M := 60.0   # --demo: Houston sends BANK this far before the first pad ...
const RUN_DEMO_RETURN_AFTER_M := 20.0  # ... and RETURN this far past it, if the player has not
const RUN_SCOOP_PER_M := 0.01          # regolith scooped per metre of soil
const RUN_SCOOP_RICH_PER_M := 0.12     # extra per metre on a rich patch
var RUN_PAD_LANE: int:                 # uplink pads sit in the middle lane; BANK reaches from any lane
	get:
		return RUN_LANES >> 1
const RUN_PAD_LENGTH_M := 6.0
const RUN_BATTERY_PER_S := 0.5         # Loadout "battery" units used per second
const RUN_BATTERY_LOW := 0.25          # share left at which Earth is warned
const RUN_RETURN_SALVAGE_SHARE := 0.5   # RETURN saves this share of the unbanked hold; pads save all (to be confirmed)
const RUN_REACH_SAFETY := 0.9           # the HUD promises this share of the battery's flat-road range
const RUN_RETURN_M := 160.0            # RETURN: extraction this far beyond where the command lands
const RUN_RETURN_RECALL_M := 60.0      # ... with the recall booster
const RUN_BANK_ROCKET_S := 4.5         # a launched cargo rocket and its smoke are gone after this
const RUN_ROAD_CHUNK_M := 60.0         # the road is built in chunks of this length on worker threads
const RUN_ROAD_NEAR_M := 100.0         # chunks this far ahead of the start are ready before the Run shows
const RUN_GUIDE_START_M := 2.0         # lane guides: lit from this far ahead of the displayed rover
const RUN_GUIDE_RANGE_M := 42.0        # ... to this far, fading out
const RUN_GUIDE_DASH_M := 1.6
const RUN_GUIDE_GAP_M := 1.4
const RUN_GUIDE_WIDTH_M := 0.16
const RUN_GUIDE_ALPHA := 0.55          # nearest opacity (markers are opaque)
const RUN_GUIDE_EDGE_ALPHA := 0.6      # road-edge guides relative to the lane boundaries
const RUN_GUIDE_TIER_ALPHA: Array[float] = [1.0, 0.8, 0.6, 0.5]    # by camera tier Mk I..IV
const RUN_GUIDE_TIER_WIDTH: Array[float] = [1.0, 0.8, 0.55, 0.45]  # sharper tiers need thinner lines
const RUN_MARKER_PULSE_HZ := 1.5
const RUN_MARKER_PULSE_MIN := 0.75     # faintest point of the marker pulse (alpha)
const RUN_MARKER_TILT := 0.6           # radians the road chevrons tilt up from flat
const RUN_KMH_PER_MPS := 3.6
const RUN_CAPTURE_SEND_S := 0.5      # --run-send spacing
const RUN_WRECK_DECEL := 10.0          # m/s^2 when the hull is gone
const RUN_RESTART_S := 2.5             # banner time before a checkpoint restart
const RUN_TUTORIAL_END_S := 3.2       # stood at the cave while Houston speaks
const RUN_TRACK_RANGE_M := 75.0        # HUD brackets on items this close to the displayed rover
const RUN_ITEM_HIDE_BEHIND_M := 1.5    # road items hide once the displayed rover is this far past them
const RUN_ITEM_END_GAP_M := 12.0       # no items this close to the mine
# CB-005 difficulty (RunDifficulty): level 0 = first run and --demo
const RUN_DIFF_MAX_LEVEL := 8
const RUN_DIFF_PER_DANGER := 2         # levels between one danger number on the globe and the next
const RUN_DIFF_RUNS_PER_LEVEL := 4     # every this many runs home the sites get one level harder ...
const RUN_DIFF_RUNS_MAX := 2           # ... up to this many
const RUN_DIFF_FAST_FROM := 4          # above this level the top speed rises too ...
const RUN_DIFF_FAST := 0.02            # ... by this much a level
# Clean driving: every RUN_STREAK_EVERY obstacles passed without a hit, scooped
# soil is worth one more, up to RUN_STREAK_MAX more. A hit starts again.
const RUN_STREAK_EVERY := 6
const RUN_STREAK_MAX := 2
const RUN_DIFF_EXTRA_ROCK := 0.12      # per level: chance that a chunk gets one more rock ...
const RUN_DIFF_EXTRA_ROCK_MAX := 0.75  # ... up to this
const RUN_DIFF_ROW_GAP_M := 30.0       # an added rock keeps this clear of every other hazard
const RUN_DIFF_TIER_HEAD_M := 80.0     # per level: the harder chunk tiers come this much sooner
const RUN_DIFF_SPEED := 0.02           # per level, on the speed multiplier (same cap)
const RUN_DIFF_DELAY_S := 0.04         # per level, on the one-way delay (same cap)
const RUN_DIFF_DEEP_FROM_M := 600.0    # this far into a run the road is one level harder ...
const RUN_DIFF_DEEP_EVERY_M := 300.0   # ... and one more every this far
# [metres into the run, what one scooped unit is worth from there] (not in --demo)
const RUN_RICHNESS: Array = [[0.0, 1], [500.0, 2], [1200.0, 3]]
const RUN_RICHER_SHOW_S := 3.5         # the "RICHER GROUND" title stays this long
const RUN_AIM_OFFSET_M := 3.0          # an aimed asteroid lands this far ahead/behind, or dead on
const RUN_AIM_HIT_M := 4.0             # ... and hits every lane within this far along the road
const RUN_AIM_SIZE := 2.2              # ... and is this much bigger
const RUN_DROP_CHANCE := 0.35          # an impact leaves something this often
const RUN_DROP_POWER_SHARE := 0.3      # ... a power-up crate rather than a chunk (flag "powerups")
const RUN_DROP_UNITS := 2              # minerals in a meteor chunk
const RUN_DROP_SPARE_S := 0.5          # flung this much further than a warning needs
const RUN_DROP_SIZE := 0.8
const RUN_DIFF_LAVA := {"lava_flow": 3, "ash_cloud": 4}   # volcanic sites: first level with each
const RUN_WARN_S := 1.5                # hazards are warned d + FEED_DELAY + this ahead
const RUN_SHAKE_S := 0.4               # camera shake when Earth sees a hit
const RUN_SHAKE_M := 0.25
const RUN_IMPACT_NEAR_M := 12.0        # CB-005 impacts: full shake and dust this close to the camera ...
const RUN_IMPACT_FAR_M := 65.0         # ... none this far
const RUN_IMPACT_DUST_S := 1.8         # the dust blast is gone after this long
const RUN_IMPACT_FOG := Vector2(2.0, 30.0)  # fog begin/end at the thickest
const RUN_FALL_S := 6.0                # sky hazards trigger this long before the rover would reach them
const RUN_FALL_HEIGHT := 28.0
const RUN_FALL_HIT_M := 3.5            # a falling rock hits the rover within this distance along its lane
const RUN_BOMB_HIT_M := 5.0
const RUN_SHADOW_CLEAR_M := 0.04       # falling-rock shadow sits this far above the highest road bump
const RUN_BOMB_GLOW_S := 3.0           # the target lane glows red this long before a lava bomb lands
const RUN_BOMB_FROM := Vector3(45.0, 0.0, -60.0)  # bombs fly in from the volcano's side (right)
## The shield volcano: far out to the right, its summit peeking over the canyon
## rim as background, well away from the road's vanishing point (#66 finding 6).
const RUN_VOLCANO_OFFSET := Vector3(330.0, 0.0, -470.0)   # from the displayed rover (inside camera far 600)
const RUN_VOLCANO_SCALE := Vector3(2.0, 6.0, 2.0)   # base about 440 m across, summit about 150 m up behind the rim
const RUN_ERUPTION_PLUME_S := 3.0      # the plume stays up this long after the bombs land
const RUN_STORM_FOG := Vector2(3.0, 32.0)  # fog begin/end inside a dust storm
const RUN_CRATE_ORE := 3
const RUN_CRATE_X := 7.2              # crates sit this far from the road centre
const RUN_DRESSING_STEP_M := 9.0       # one small piece per side every this many metres
const RUN_DRESSING_CRYSTAL_CHANCE := 0.35  # chance of a crystal cluster beside a boulder
const RUN_DRESSING_DRAW_M := 140.0     # dressing beyond this is not drawn (fog hides it anyway)
const RUN_BOOST_MULT := 1.4            # booster: speed multiplier
const RUN_BOOST_S := 3.0
const RUN_PREDICTOR_S := 5.0           # predictor: true position shown this long
const RUN_SIGNAL_BOOST_S := 5.0        # signal boost: delay halved this long
const RUN_SIGNAL_BOOST_SCALE := 0.5
const RUN_SIGNAL_BOOST_RATE := 0.6     # signal boost: the delay changes by at most this many s per s
const RUN_SOLKIN_START_M := 55.0       # the message starts when the displayed rover is this far before the Solkin
const RUN_SOLKIN_CPS := 16.0           # message typing speed, characters per second
const RUN_SOLKIN_GRACE_S := 0.6        # replies still count this long after the message finishes
const RUN_SOLKIN_ORE := 3              # gift for a good reply
const RUN_SOLKIN_X := 7.5              # the Solkin stands this far from the road centre
const RUN_STORM_FADE_MPS := 165.0      # metres of fog distance per second while it thickens or clears (about 1.7 s from clear air)

## Echo minibosses (CB-003 §5, enemies/)
## The miniboss (CB-005 step 7): where in a surface run it waits on each site and
## how much armour it has. A site not listed has none.
const ECHO_BOSS_SITES := {
	"plains_of_dust": {"at": 450.0, "hp": 60},
	"ash_ridge": {"at": 400.0, "hp": 80},
	"deep_canyon": {"at": 350.0, "hp": 100},
	"polar_rim": {"at": 500.0, "hp": 80},  # throws are warned earlier on ice
}
const ECHO_ANNOUNCE_M := 90.0          # warned this far before it
const ECHO_STAYS_S := Vector2(30.0, 45.0)
const ECHO_HURLER_HP := 100.0          # off a site (the demo scene, tests)
# It rears up on a steady beat; only then do shots bite.
const ECHO_OPEN_FIRST_S := 3.0
const ECHO_OPEN_EVERY_S := 5.0
const ECHO_OPEN_S := 1.8
const ECHO_ARMOUR_MULT := 0.1          # damage share while hunched
const ECHO_SHARDS_DROPPED := 2         # for driving it off ...
const ECHO_REWARD := {"iron": 30, "lumenite": 5}  # ... and this, straight to the stores
const ECHO_LANCE_COOLANT := 3          # units carried for the Tachyon lance
# It holds a throw until a neighbouring lane is free of rocks this far round the strike.
const ECHO_CLEAR_BEFORE_M := 30.0
const ECHO_CLEAR_AFTER_M := 20.0
const ECHO_FIRST_ATTACK_S := 2.0
const ECHO_ATTACK_GAP_S := 2.5         # one attack at a time, this long after the last landed
const ECHO_BOULDER_LEAD_S := 4.0       # wanted warnings; raised to d + FEED_DELAY + margin
const ECHO_ROCK_LEAD_S := 3.5
const ECHO_BOULDER_ROLL_MPS := 10.0    # how fast it is drawn rolling towards the rover
const ECHO_DIG_DEPLOY_S := 0.8
const ECHO_DIG_LASTS_S := 3.0
const ECHO_DIG_RELOAD_S := 8.0
const ECHO_TRENCH_FIRST_M := 60.0      # authored trenches start this far beyond the rover ...
const ECHO_TRENCH_EVERY_M := 45.0
const ECHO_TRENCH_LENGTH_M := 14.0
const ECHO_TRENCH_LANES: Array[int] = [0, -1, 1]  # ... the lanes taking turns, from the middle one
const RUN_ITEM_DRAW_AHEAD_M := 220.0   # trench grooves are drawn this far ahead

## The Silence, the final boss (CB-005, bosses/silence/)
const SILENCE_SPEED_STEP := 1          # the rover's speed for the whole fight
const SILENCE_HULL := 3                # least hull, whatever the chassis
const SILENCE_DELAY := 0.5             # d in the bombardment
const SILENCE_STATIC_DELAY := 0.5      # d once the jammer attacks the feed
const SILENCE_SURGE_DELAY := 0.5       # d just before IN SYNC
const SILENCE_DELAY_RATE := 0.4        # d changes no faster than this (s per s)
const SILENCE_MISS_DELAY := 0.15       # each missed missile adds this ...
const SILENCE_MISS_DELAY_MAX := 0.6    # ... up to this
const SILENCE_NODE_DELAY := 0.1        # each node destroyed takes this off
const SILENCE_PULSE_DELAY := 0.3       # a jammer pulse adds this ...
const SILENCE_PULSE_EVERY_S := 19.0
const SILENCE_PULSE_WARN_S := 3.0
const SILENCE_PULSE_HOLD_S := 6.0      # ... for this long, ramps included
const SILENCE_LEAD_S := 4.0            # wanted warning; raised to d + pulse + f + margin
const SILENCE_MARGIN_S := 1.5          # CB-003 §5.3
const SILENCE_SYNC_LEAD_S := 1.7       # warnings while the link is live
## Seconds between one volley's last strike and the next one's first, by phase
## (bombardment, static, surge, in sync). Under 0.7 a lane change cannot fit.
const SILENCE_GAP_S: Array[float] = [1.5, 1.3, 1.2, 1.1]
const SILENCE_FLOOD_S := 4.5           # a flooded lane stays this long
const SILENCE_DEAF_S := 3.5            # a lane with no uplink stays this long
const SILENCE_CLEAR_S := 4.0           # an interceptor clears its lane for this long
const SILENCE_TITAN_FIRST_S := 24.0    # the first wall across all three lanes ...
const SILENCE_TITAN_EVERY_S := 30.0    # ... and then this often
const SILENCE_TITAN_AIM_S := 2.5       # time to choose a lane for the interceptor
const SILENCE_TURRET_COOL_S := 12.0    # the auto-turret shoots one rock this often
## Phase 1: shield nodes, struck by Earth missiles.
const SILENCE_NODES := 4
const SILENCE_NODE_BEAT_S := 2.8       # the front node holds a lane this long ...
const SILENCE_NODE_SLIDE_S := 0.6      # ... the first part of it on the move
const SILENCE_NODE_LANES: Array[int] = [0, 1, 2, 1]
const SILENCE_MISSILES_NEEDED := 6     # readiness: Earth missiles shipped
## Phase 2: the marked copy, struck by the laser array.
const SILENCE_SHIELD_HITS := 3         # laser hits + 1; one fewer per lost attempt
const SILENCE_MARK_LATE_S := 1.8
const SILENCE_MARK_EARLY_S := 0.4
const SILENCE_MARK_TRUST := 3          # trust for the early, certain mark
const SILENCE_MARK_CHANCE := 0.6       # chance of a mark at no trust
const SILENCE_REACT_S := 1.4
## Phase 3: the core, struck by the Tachyon lance down the rover's own lane.
const SILENCE_SURGE_S := 9.0
const SILENCE_SYNC_S := 20.0
const SILENCE_CORE_HITS := 5           # at most one a beat, of about 8
const SILENCE_CORE_BEAT_S := 2.4
const SILENCE_CORE_SLIDE_S := 0.35
const SILENCE_LANCE_RELOAD_S := 1.2
const SILENCE_TRUST_NEEDED := 2        # readiness
# --demo's cut of the fight (SilenceDemoCut), the end of the tour.
const SILENCE_DEMO_NODES := 4          # missiles to land before IN SYNC ...
const SILENCE_DEMO_SYNC_AT_S := 30.0   # ... which comes by now in any case
const SILENCE_DEMO_SYNC_S := 11.0       # IN SYNC until the cut
const SILENCE_DEMO_CORE_HITS := 9       # more than can be landed by then: it stays mid-fight
const SILENCE_DEMO_TITLE_S := 3.5      # "IN SYNC" in large words
const SILENCE_DEMO_CARD_S := 3.5       # "To be continued"
const SILENCE_DEMO_SEED := 7           # --demo always gets the same volleys

# --- Mining (C) -------------------------------------------------------------
const MINING_DELAY := 5.0
const MINING_STEP_S := 0.5
# 4c conjunction. The countdown starts at the first upload, or at BLACKOUT_AT - WARN
# if there is none. WARN is under 10 s so the planted rock still lands ahead of a rover
# that started at the upload (uplink 5 s + 11 tiles at 2 tiles/s).
const MINING_BLACKOUT_AT := 40.0
const MINING_BLACKOUT_AT_DEMO := 25.0
const MINING_BLACKOUT_WARN := 8.0
const MINING_BLACKOUT_WARN_DEMO := 6.0
const MINING_BLACKOUT_DURATION := 30.0
const MINING_BLACKOUT_DURATION_DEMO := 20.0
const MINING_ROCKFALL_AFTER := 0.5  # seconds into the blackout
const MINING_ROCKFALL_DROP_HEIGHT := 7.0  # metres; the drop Earth sees when the link returns
const MINING_ROCKFALL_DROP_S := 0.45
const MINING_ROCKFALL_TRACK_S := 6.0  # hazard brackets on the new rocks
const MINING_COST_MOVE := 0.01  # battery (0..1) per action
const MINING_COST_TURN := 0.005
const MINING_COST_DRILL := 0.02
const MINING_COST_WAIT := 0.002
const MINING_BATTERY_LOW := 0.25  # the `battery low` condition
const MINING_LEVELS: Array[String] = ["4a", "4b", "4c"]
const MINING_DEMO_START_LEVEL := 2  # demo mode starts at 4c
const MINING_RESULT_HOLD_S := 1.5  # after telemetry shows the result, before the next level
const MINING_AUTOPLAY_AFTER_S := 1.0  # --autoplay uploads the level's solution after this
const MINING_CAM_PITCH_DEG := 50.0
const MINING_CAM_DISTANCE := 25.5
const MINING_CAM_FOV := 40.0
const MINING_CAM_TARGET_Z := 0.4
const MINING_CAM_H_OFFSET := 1.8  # slides the grid left of the block editor
const MINING_EDITOR_WIDTH := 470.0  # block editor, right third (HUD space, 1600x900)
const MINING_EDITOR_TOP := 116.0  # below the link panel
const MINING_EDITOR_BOTTOM := 100.0  # clears the radio subtitle (bottom centre)
const MINING_QUAKE_STUN_STEPS := 4  # steps a rover caught in a quake loses
const MINING_QUAKE_SHAKE_S := 3.0  # the grid shakes over the last seconds before a quake
const MINING_QUAKE_SHAKE_M := 0.12

# --- Dig (C) -----------------------------------------------------------------
const DIG_TIME_S := {"regolith": 2.0, "sandstone": 4.0, "basalt": 7.0, "crust": 10.0,
	"magma_margin": 12.0}  # per tile, drill tier 1
const DIG_DRILL_SPEED: Array[float] = [1.0, 0.65, 0.45]  # time multiplier by drill tier 1..3
const DIG_MOVE_S := 0.6      # one tile of open tunnel
const DIG_EXTRACT_S := 1.5
const DIG_WAIT_S := 1.0
const DIG_BRACE_S := 2.0
const DIG_COST_WAIT := 0.002
const DIG_COST_BLOCKED := 0.004
const DIG_COST_PER_DIG_S := 0.006  # battery (0..1) per second of digging
const DIG_COST_MOVE := 0.005
const DIG_COST_EXTRACT := 0.01
const DIG_SONAR_RADIUS := 3        # tiles mapped around the bot by a ping
const DIG_PROBE_RADIUS := 6.0      # tiles the echo probe reaches
const DIG_TIME_SCALE_DEMO := 0.25  # --demo: every action this much of its time
const DIG_BATTERY_UNITS := 60.0    # Loadout battery that is one DigWorld charge (the Scrap Bot)
const DIG_RESULT_HOLD_S := 2.0     # Earth sees the end this long before the results
const DIG_STRANDED_S := 6.0        # below the shadow with no program for this long: lost
const DIG_AUTOPLAY_AFTER_S := 3.0  # --autoplay uploads the level's program then
## CB-005: layered, top-down digs (docs/CONTRACTS.md §15).
const RADIO_SHADOW_DEPTH := 60.0   # m: the L3/L4 boundary; no command arrives below it
const DIG_LAYER_SIZE := Vector2i(20, 14)  # tiles in one layer
const SONAR_PING_INTERVAL := 4.0   # s between automatic sonar pings on a dig
const AUTODIG_YIELD_MULT := 0.5    # what each trip of a repeating auto-dig pays
const DIG_TUTORIAL_DELAY := 0.8    # s: the L1 cave tutorial, relayed through the orbiter
const DIG_LIFT_S := 2.0             # the shaft lift, per layer travelled
const DIG_WEAR_PER_DIG_S := 0.002   # drill wear (0..1) per second of digging
const DIG_AUTOPLAY_STEP_S := 0.4    # --autoplay presses the next dig command this often

# --- Sieving (C) ------------------------------------------------------------
const REFINERY_MULT: Array[float] = [1.0, 1.25, 1.5, 1.8]  # yield multiplier by refinery tier 0..3


## Picks the demo value when the game runs with --demo.
func pick(normal: Variant, demo: Variant) -> Variant:
	return demo if GameState.demo_mode else normal

# --- Ice and Polar Rim (CB-003 §2; WS-4) ------------------------------------
# Keep WS-4 values in this block at the end of the file (fewer merge conflicts).
const ICE_NOTICE_S := 2.0              # ICE · LOW GRIP about this long ahead ...
const ICE_NOTICE_MARGIN_S := 0.5       # ... and always this much more than d + FEED_DELAY
const POLAR_BATTERY_DRAIN_MULT := 1.5  # cold drains the battery faster

# --- Lava hazards (CB-005; volcanic environment) ----------------------------
const LAVA_NOTICE_S := 3.0             # warned at least this long ahead (and d + f + 2 s)
const LAVA_PATCH_S := 4.0              # a lava bomb's patch stays hot this long
const LAVA_FLOW_S := 4.0               # a flow runs this long ...
const LAVA_FLOW_EARLY_S := 1.5         # ... starting this long before the rover would arrive
const LAVA_ADVANCE_S := 1.6            # the flow's front crosses in this long, arriving at the strike
const LAVA_COOL_S := 1.8               # a spent flow or patch crusts to black in this long
const LAVA_ASH_S := 3.0                # an ash cloud blinds the feed this long
const LAVA_ASH_FADE_S := 0.5
const LAVA_FAIR_GAP_S := 1.0           # roads keep a lane open within this time at top speed
