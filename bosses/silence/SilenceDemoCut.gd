extends Node
## --demo's cut of The Silence, the end of the tour: the kit is granted, a
## shockwave opens, Earth's missiles take the nodes, the link snaps to IN SYNC
## and the picture cuts mid-fight to "To be continued". It cannot be lost, and a
## player who misses still reaches the ending. The arena adds one when it has
## the "demo_cut" meta. Owner: final boss.

const Fight := preload("res://bosses/silence/SilenceFight.gd")
const Kit := preload("res://bosses/silence/SilenceKit.gd")

var _arena: Mission
var _fight: Fight
var _from := 0.0
var _card_for := -1.0


func _init(arena: Mission) -> void:
	name = "DemoCut"
	_arena = arena
	Kit.grant()   # before the arena reads the loadout and the missiles


func setup(fight: Fight) -> void:
	_fight = fight
	_from = Link.now
	fight.nodes = Tuning.SILENCE_DEMO_NODES
	fight.after_bombardment = Fight.SYNC
	fight.core_hits = Tuning.SILENCE_DEMO_CORE_HITS
	fight.opening.assign(["wave", "rocks", "wave"])
	fight.no_titan()


func is_done() -> bool:
	return _card_for >= 0.0


## Cuts to the card at once (--present wants only a few seconds of the fight).
func cut_now() -> void:
	if _fight != null and not is_done():
		_cut_to_card()


func _physics_process(_delta: float) -> void:
	if _fight == null or is_done():
		return
	_fight.rover.hull = maxi(_fight.rover.hull, Tuning.HULL_MAX)
	_fight.missiles = maxi(_fight.missiles, 1)
	if _fight.phase == Fight.BOMBARDMENT \
			and Link.now - _from >= Tuning.SILENCE_DEMO_SYNC_AT_S:
		_fight.skip_to(Fight.SYNC)


func _process(delta: float) -> void:
	if _fight == null:
		return
	if is_done():
		_card_for += delta
		if _card_for >= Tuning.SILENCE_DEMO_CARD_S:
			set_process(false)
			var result: Dictionary = _arena.result()
			result["reason"] = "demo_cut"
			_arena.finish(result)
	elif _fight.phase == Fight.SYNC \
			and Link.now - _fight.phase_started >= Tuning.SILENCE_DEMO_SYNC_S:
		_cut_to_card()


## Freezes the fight under black: nothing more is said, heard or driven.
func _cut_to_card() -> void:
	_card_for = 0.0
	_arena.set_physics_process(false)
	_arena.set_process(false)
	_arena.set_process_unhandled_input(false)
	HUD.clear()
	HUD.set_mode("")
	Audio.stop_voice()
	Audio.sfx("powerup")
	var layer := CanvasLayer.new()
	layer.layer = 15   # over the HUD, under Main's wipe
	add_child(layer)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(black)
	var title := HudStyle.text(StoryText.text("titles", "to_be_continued"), 54, HudStyle.TEXT, "title")
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	black.add_child(title)
