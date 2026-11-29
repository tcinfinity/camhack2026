extends Control
## Captures of the top-down dig map: the Deep Canyon's second layer, mapped and dug
## about as far as docs/design/13, or with --layer=1 the tutorial cave. Not part of
## the game. Owner: C.
## tools/godot.sh --path . res://missions/dig/DigLayerPreview.tscn -- --capture=out/dig.png

const DigSite := preload("res://missions/dig/DigSite.gd")
const DigLayerView := preload("res://missions/dig/DigLayerView.gd")


func _ready() -> void:
	var dig := DigState.new(DigSite.level("deep_canyon"))
	var view := DigLayerView.new()
	add_child(view)
	if GameState.arg_value("--layer", "2") == "1":
		for at: Vector2i in [Vector2i(6, 6), Vector2i(10, 6)]:
			dig.sonar.ping(at, 4)
		dig.rover_cell = Vector2i(9, 6)
		view.show_survey(dig.survey())
		view.set_path([Vector2i(9, 6), Vector2i(10, 6), Vector2i(11, 6), Vector2i(12, 6)])
		return
	dig.layer = 2
	for at: Vector2i in [Vector2i(9, 2), Vector2i(4, 4), Vector2i(6, 7), Vector2i(10, 6), Vector2i(10, 8), Vector2i(12, 3)]:
		dig.sonar.ping(at, 4)
	dig.rover_cell = Vector2i(10, 9)
	dig.heading = DigState.SOUTH
	view.show_survey(dig.survey())
	view.set_path([Vector2i(10, 9), Vector2i(10, 10), Vector2i(10, 11), Vector2i(11, 11), Vector2i(12, 11)])
