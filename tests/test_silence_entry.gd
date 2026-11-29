extends "res://tests/TestCase.gd"
## The way into the final fight (CB-005): the readiness checklist gates normal
## play, and the dev skip grants everything it asks for.

const Kit := preload("res://bosses/silence/SilenceKit.gd")
const BRIEFING := preload("res://bosses/silence/SilenceBriefing.tscn")


func before() -> void:
	SaveGame.new_game()


func after() -> void:
	SaveGame.new_game()


func _left() -> Array:
	return Bosses.readiness("silence").filter(func(i: Dictionary) -> bool: return not i["done"]) \
			.map(func(i: Dictionary) -> String: return i["item"])


func test_a_new_game_is_not_ready() -> void:
	check_eq(Bosses.readiness("silence").size(), 8)
	check_eq(_left().size(), 8, "nothing is done yet")
	check(not Bosses.can_enter("silence"))
	check(not Bosses.can_enter("mirror"), "only the final boss is gated this way")


func test_the_dev_kit_meets_every_item() -> void:
	Kit.grant()
	check_eq(_left(), [], "all met")
	check(Bosses.can_enter("silence"))


func test_each_missing_piece_keeps_the_gate_shut() -> void:
	var breaks: Array[Callable] = [
		func() -> void: GameState.story[Shipments.MISSILES] = Tuning.SILENCE_MISSILES_NEEDED - 1,
		func() -> void: GameState.buildings["armoury"] = 2,
		func() -> void: GameState.buildings["comms_array"] = 2,
		func() -> void: GameState.story["laser_array"] = 0,
		func() -> void: GameState.story["orbital_interceptor"] = 0,
		func() -> void: Loadout.toggle_module("tachyon_lance"),
		func() -> void: Loadout.toggle_module("shield"),
		func() -> void: GameState.solkin_trust = Tuning.SILENCE_TRUST_NEEDED - 1,
	]
	for i in breaks.size():
		SaveGame.new_game()
		Kit.grant()
		breaks[i].call()
		check_eq(_left().size(), 1, "item %d alone is missing: %s" % [i, _left()])
		check(not Bosses.can_enter("silence"), "item %d" % i)


func test_the_briefing_only_engages_when_ready() -> void:
	for ready: bool in [false, true]:
		SaveGame.new_game()
		if ready:
			Kit.grant()
		var screen: Control = BRIEFING.instantiate()
		tree.root.add_child(screen)
		check_eq(screen.engage_button.disabled, not ready, "ready=%s" % ready)
		screen.free()


func test_the_dev_panel_has_the_skip() -> void:
	var panel := DevPanel.new()
	tree.root.add_child(panel)
	var texts: Array = panel.find_children("*", "Button", true, false) \
			.map(func(b: Button) -> String: return b.text)
	check("FINAL BOSS (DEV KIT)" in texts, str(texts))
	panel.free()


## --boss-final goes from the title straight into the fight with the kit.
func test_the_flag_starts_the_fight() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--fixed-fps",
		"60", "--path", ProjectSettings.globalize_path("res://"), "--", "--boss-final", "--autoplay",
		"--silence-seed=7"]), out, true)
	var log_text := "\n".join(out)
	check_eq(code, 0, "exit code (1 = lost)")
	check(log_text.contains("SILENCE result {") and log_text.contains("\"won\":true"), "won")
	for bad: String in ["SCRIPT ERROR", "ERROR:", "Parse Error"]:
		check(not log_text.contains(bad), "log has no '%s'" % bad)
