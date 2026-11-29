extends Control
## Every resource icon at 16-64 px, for review.
## Capture: tools/godot.sh --path . res://art/icons/IconSheet.tscn -- --capture=out/icons.png --capture-after=1

const SIZES: Array[int] = [16, 20, 24, 32, 48, 64]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(LoadoutScreen.backdrop())
	var grid := GridContainer.new()
	grid.columns = SIZES.size() + 1
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 22)
	grid.position = Vector2(HudStyle.INSET, HudStyle.INSET)
	add_child(grid)
	grid.add_child(HudStyle.label("px", 17, HudStyle.TEXT_DIM))
	for s in SIZES:
		grid.add_child(HudStyle.label(str(s), 17, HudStyle.TEXT_DIM, "mono"))
	for id: String in ResourceIcon.SHAPES:
		grid.add_child(HudStyle.label(id.replace("_", " ").capitalize(), 20, ResourceIcon.color(id), "bold"))
		for s in SIZES:
			grid.add_child(ResourceIcon.make(id, s))
