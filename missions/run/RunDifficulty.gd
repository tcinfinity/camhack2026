class_name RunDifficulty
extends RefCounted
## CB-005: how hard a prospecting run is. Level 0 (the first run and --demo) is
## the road as it always was; from the second run on the level rises by one per
## run that came home, plus the site's own (Tuning.RUN_DIFF_*). Higher levels:
## more rocks, later tiers sooner, new kinds of chunk (levels/run_chunks.json
## "unlocks"), a little more speed and delay.

const RUNS := "surface_runs"   # GameState.story, saved


## Surface runs that came home. A save from before the counter has done one if
## it found a deposit.
static func runs_done() -> int:
	var found: Array = GameState.story.get("deposits", [])
	return maxi(int(GameState.story.get(RUNS, 0)), 0 if found.is_empty() else 1)


## A run is over. Call before the flow adds the run's deposit.
static func record(reason: String) -> void:
	if reason == "returned" and not GameState.demo_mode:
		GameState.story[RUNS] = runs_done() + 1


static func level(site_id: String) -> int:
	var done := runs_done()
	if done == 0 or GameState.demo_mode:
		return 0
	return mini(done + int(Tuning.RUN_DIFF_SITE.get(site_id, 0)), Tuning.RUN_DIFF_MAX_LEVEL)


## Speed multiplier at `metres`: a harder run is faster sooner, never faster
## than the cap.
static func speed_mult(metres: float, level_n: int) -> float:
	return minf(RunGenerator.speed_mult(metres) + Tuning.RUN_DIFF_SPEED * level_n,
		Tuning.RUN_SPEED_MULT_MAX)


static func delay_at(metres: float, level_n: int, relay_factor := 1.0) -> float:
	return minf(RunGenerator.delay_at(metres, relay_factor) + Tuning.RUN_DIFF_DELAY_S * level_n,
		Tuning.RUN_RELAY_DELAY_MAX)


## How far ahead of the displayed rover road hazards are bracketed, so that one
## approached at `speed` is warned d + f + RUN_WARN_S ahead.
static func warn_range(speed: float, delay: float) -> float:
	return maxf(Tuning.RUN_TRACK_RANGE_M, speed * (delay + Tuning.FEED_DELAY + Tuning.RUN_WARN_S) + 1.0)
