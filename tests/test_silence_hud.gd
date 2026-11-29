extends "res://tests/TestCase.gd"
## The Silence's HUD kept tidy: one weapons bar with reload rings and Earth's
## countdown, one threat tag in the world, no boxed panels.

const SCENE := preload("res://bosses/silence/SilenceArena.tscn")
const Kit := preload("res://bosses/silence/SilenceKit.gd")
const Fight := preload("res://bosses/silence/SilenceFight.gd")
const Bar := preload("res://hud/WeaponBar.gd")
const DT := 1.0 / 60.0

var arena: Mission


func before() -> void:
	Link.auto_step = false
	SaveGame.new_game()
	Kit.grant()


func after() -> void:
	if is_instance_valid(arena):
		arena.free()
	SaveGame.new_game()
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true


func _open() -> void:
	arena = SCENE.instantiate()
	tree.root.add_child(arena)
	arena.set_physics_process(false)
	arena.set_process(false)


func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		Link.advance(DT)
		arena._physics_process(DT)
		arena._process(DT)
		t += DT


func _slot(id: String) -> Dictionary:
	for s: Dictionary in arena.weapon_slots():
		if s["id"] == id:
			return s
	return {}


func test_the_bar_lists_each_weapon_greyed_outside_its_phase() -> void:
	_open()
	_run(0.2)
	var ids: Array = arena.weapon_slots().map(func(s: Dictionary) -> String: return s["id"])
	check_eq(ids, [Fight.MISSILE, Fight.LASER, Fight.INTERCEPTOR, Fight.LANCE], "every weapon, in order")
	check(_slot(Fight.MISSILE)["available"], "missiles in the bombardment")
	check(not _slot(Fight.LASER)["available"], "the laser waits for the static")
	check(not _slot(Fight.LANCE)["available"], "the lance waits for the sync")
	check_eq(_slot(Fight.INTERCEPTOR)["key"], "J K L", "keys on the slot")
	check(HUD._weapons.visible, "the HUD shows the bar")
	check_eq(HUD._weapons.slots.size(), 4, "fed every frame")


func test_a_called_missile_reloads_and_counts_down_on_its_slot() -> void:
	_open()
	_run(0.2)
	var before_count: int = _slot(Fight.MISSILE)["count"]
	check_eq(arena.fight.fire_missile(1), "", "fired")
	_run(0.1)
	var slot := _slot(Fight.MISSILE)
	check_eq(slot["count"], before_count - 1, "one fewer")
	check(slot["ready"] < 1.0, "the ring empties and refills")
	check(slot["lands_in"] > 0.0, "Earth's lag shown on the slot")
	check(Bar.countdown(slot).begins_with("LANDS "), "as LANDS x.x s")


func test_one_world_tag_for_the_threats() -> void:
	_open()
	_run(14.0)   # volleys are up by now
	var hazards := 0
	for t: Dictionary in HUD._tracker._tracks.values():
		if t.get("kind", "") == "hazard":
			hazards += 1
	check(hazards <= 1, "at most one threat tagged, got %d" % hazards)
	check(not arena._orbit.inset_visible(), "no orbit inset box")


func test_the_boss_mode_drops_the_run_rows_and_lifts_the_radio() -> void:
	HUD.clear()
	HUD.set_mode("boss")
	HUD.set_status({"speed": 40.0, "hull": 2})
	for row: String in ["slope", "powerup", "ore"]:
		check(not HUD._status_panel.row(row).visible, "no %s row" % row)
	HUD.set_weapons([{"id": "earth_missiles", "name": "Missiles", "key": "1 2 3", "ready": 0.5,
		"count": 3, "available": true, "lands_in": 4.2}])
	var bar: Control = HUD._weapons
	check_near(bar.position.x + bar.size.x * 0.5, HUD._frame.size.x * 0.5, 1.0, "bottom centre")
	check(HUD._radio.bottom >= bar.HEIGHT + bar.BOTTOM, "radio line above the bar")
	check(bar.position.x + bar.size.x < HUD._status_panel.position.x, "clear of the status block")
	HUD.set_weapons([])
	check(not bar.visible, "an empty list hides it")
	check_near(HUD._radio.bottom, HUD._radio.BOTTOM, 0.01, "radio back")


func test_the_boss_bar_drains_across_the_phases() -> void:
	_open()
	_run(0.2)
	var bar: Control = HUD._boss
	check(bar.visible, "top centre")
	check_eq(bar.title, "THE SILENCE · BOMBARDMENT", "name and phase")
	check_near(bar.health(), 1.0, 0.001, "full at the start")
	check_near(bar.position.x + bar.size.x * 0.5, HUD._frame.size.x * 0.5, 1.0, "centred")
	check(HUD._banner.position.y >= bar.position.y + bar.size.y, "phase banners under it")
	check_eq(HUD._objective._title.text, "OBJECTIVE", "the objective no longer names the phase")
	arena.fight.skip_to(Fight.STATIC)
	_run(0.2)
	check(bar.health() <= 0.75, "a phase gone")


func test_the_radio_line_never_sits_on_the_weapons_bar() -> void:
	HUD.clear()
	HUD.set_mode("boss")
	HUD.set_weapons([{"id": "earth_missiles", "name": "Missiles", "key": "1 2 3", "ready": 1.0,
		"count": 3, "available": true, "lands_in": 4.2},
		{"id": "laser_array", "name": "Laser", "key": "1 2 3", "ready": 0.3, "count": -1,
		"available": false, "lands_in": -1.0}])
	HUD._radio.show_line("It's flooding your feed with copies. Fire the laser only at the one the Solkin mark, and only then.", 2.0)
	HUD._radio.place()
	var bar: Control = HUD._weapons
	var radio: Control = HUD._radio
	check(radio.position.y + radio.size.y <= bar.position.y - 8.0, "a two-line radio line ends above the bar")
	check(bar.SLOT_W >= 124.0 and bar.RING_R >= 22.0, "larger slots")
	var wash: Rect2 = bar.wash_rect()
	check(wash.encloses(Rect2(Vector2.ZERO, bar.size)), "the wash reaches past every slot")
	check(wash.end.y >= bar.size.y + bar.BOTTOM - 0.5, "down to the screen edge")
	HUD.clear()
