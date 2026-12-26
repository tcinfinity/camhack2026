class_name RunDifficulty
extends RefCounted
## CB-005: how hard a prospecting run is. Level 0 (the first run and --demo) is
## the road as it always was. From the second run on the site decides: danger 1 on
## the globe starts at level 1, danger 2 at 3, danger 3 at 5, danger 4 at 7, and
## runs that came home add up to two (Tuning.RUN_DIFF_*). Higher levels: a wider
## road with fuller rows (lanes()),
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
	var danger := int(SiteCatalog.site(site_id).get("danger", 1))
	var more := mini(done / Tuning.RUN_DIFF_RUNS_PER_LEVEL, Tuning.RUN_DIFF_RUNS_MAX)
	return mini(1 + (danger - 1) * Tuning.RUN_DIFF_PER_DANGER + more, Tuning.RUN_DIFF_MAX_LEVEL)


## Lanes of the road at a level.
static func lanes(level_n: int) -> int:
	return Tuning.RUN_LANES_WIDE if level_n >= Tuning.RUN_WIDE_FROM_LEVEL else Tuning.RUN_LANES_BASE


## What clean driving adds to the worth of a scooped unit.
static func streak_bonus(streak: int) -> int:
	return mini(streak / Tuning.RUN_STREAK_EVERY, Tuning.RUN_STREAK_MAX)


## Speed multiplier at `metres`: a harder run is faster sooner, and the hardest
## have a higher cap.
static func speed_mult(metres: float, level_n: int) -> float:
	var cap := Tuning.RUN_SPEED_MULT_MAX \
		+ Tuning.RUN_DIFF_FAST * maxi(level_n - Tuning.RUN_DIFF_FAST_FROM, 0)
	return minf(RunGenerator.speed_mult(metres) + Tuning.RUN_DIFF_SPEED * level_n, cap)


static func delay_at(metres: float, level_n: int, relay_factor := 1.0) -> float:
	return minf(RunGenerator.delay_at(metres, relay_factor) + Tuning.RUN_DIFF_DELAY_S * level_n,
		Tuning.RUN_RELAY_DELAY_MAX)


## How far ahead of the displayed rover road hazards are bracketed, so that one
## approached at `speed` is warned d + f + RUN_WARN_S ahead.
static func warn_range(speed: float, delay: float) -> float:
	return maxf(Tuning.RUN_TRACK_RANGE_M, speed * (delay + Tuning.FEED_DELAY + Tuning.RUN_WARN_S) + 1.0)
