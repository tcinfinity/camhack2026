extends "res://tests/TestCase.gd"
## Background and automated digs (CB-005 §6.4): resolved by simulation on the layered model.

const DigSite := preload("res://missions/dig/DigSite.gd")
const SITE := "plains_of_dust"

var _snapshot := {}


func before() -> void:
	_snapshot = SaveGame.snapshot()
	SaveGame.new_game()


func after() -> void:
	SaveGame.restore(_snapshot)


## Three tiles east to the first deposit, take it, come home.
func _program() -> Array:
	return DigSite.level(SITE)["program"]


func _ore() -> Dictionary:
	return DigSite.level(SITE)["layers"][0]["ore"][0]


func test_a_background_dig_waits_for_the_next_mission_then_pays_in_full() -> void:
	var res: String = _ore()["res"]
	var units: int = _ore()["units"]
	AutoDig.start(_program(), SITE)
	check_eq(Economy.amount(res), 0, "nothing is paid at the upload")
	check(AutoDig.status(SITE)["running"])
	var reports := AutoDig.resolve_after_run()
	check_eq(reports.size(), 1)
	check_eq(reports[0]["res"], {res: units})
	check_eq(Economy.amount(res), units)
	check(not AutoDig.status(SITE)["running"], "one trip without auto_dig")
	check_eq(AutoDig.status(SITE)["trips"], 1)
	check_eq(AutoDig.resolve_after_run(), [] as Array[Dictionary])


func test_auto_dig_repeats_at_reduced_yield_until_the_seam_is_worked_out() -> void:
	GameState.buildings["workshop"] = 3
	var res: String = _ore()["res"]
	var half := roundi(int(_ore()["units"]) * Tuning.AUTODIG_YIELD_MULT)
	AutoDig.start(_program(), SITE)
	var first: Dictionary = AutoDig.resolve_after_run()[0]
	check_eq(first["res"], {res: half})
	check(first["running"] and AutoDig.status(SITE)["repeating"])
	var second: Dictionary = AutoDig.resolve_after_run()[0]
	check_eq(second["res"], {}, "ore taken stays taken")
	check(not second["running"], "an empty trip ends the automation")
	check_eq(Economy.amount(res), half)


func test_a_lost_rover_loses_its_cargo_and_ends_the_automation() -> void:
	GameState.buildings["workshop"] = 3
	AutoDig.start([{"op": "forward", "n": 3}, {"op": "extract"}, {"op": "wait", "n": 2000}], SITE)
	var report: Dictionary = AutoDig.resolve_after_run()[0]
	check(report["lost"])
	check_eq(report["res"], {})
	check_eq(Economy.amount(_ore()["res"]), 0)
	check(not AutoDig.status(SITE)["running"])
	check(AutoDig.status(SITE)["lost"])


func test_a_stopped_dig_does_not_run() -> void:
	GameState.buildings["workshop"] = 3
	AutoDig.start(_program(), SITE)
	AutoDig.stop(SITE)
	check(not AutoDig.status(SITE)["running"])
	check_eq(AutoDig.resolve_after_run().size(), 0)


func test_the_dig_it_was_started_from_does_not_count_as_the_next_mission() -> void:
	RunState.begin("dig", SITE, 8)
	AutoDig.start(_program(), SITE)
	RunState.finish("returned")
	check_eq(AutoDig.resolve_after_run().size(), 0)
	check_eq(AutoDig.resolve_after_run().size(), 1)


func test_running_digs_and_unread_reports_are_saved() -> void:
	GameState.buildings["workshop"] = 3
	AutoDig.start(_program(), SITE)
	AutoDig.resolve_after_run()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.snapshot()))
	SaveGame.new_game()
	check(not AutoDig.status(SITE)["running"])
	SaveGame.restore(saved)
	check(AutoDig.status(SITE)["running"])
	var reports := AutoDig.take_reports()
	check_eq(reports.size(), 1)
	check_eq(AutoDig.take_reports().size(), 0, "each is told once")
	check_eq(AutoDig.resolve_after_run()[0]["res"], {}, "the seam stays taken after a load")


func test_the_hub_line_says_what_came_home_and_how_it_went() -> void:
	var DigReport := load("res://scenes/DigReport.gd")
	check_eq(DigReport.line({"site_id": SITE, "res": {"lumenite": 3}, "lost": false, "reason": "", "running": true}),
		"Plains of Dust · banked 3 lumenite · still digging")
	check_eq(DigReport.line({"site_id": SITE, "res": {}, "lost": true, "reason": "gas", "running": false}),
		"Plains of Dust · rover lost: gas explosion")
