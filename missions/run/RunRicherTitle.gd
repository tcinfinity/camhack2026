class_name RunRicherTitle
extends CanvasLayer
## CB-005: "RICHER GROUND ×2" across the middle of the screen for a moment,
## under the HUD, then gone.

var _label: Label
var _age := 0.0


func _init(mult: int) -> void:
	layer = 5
	_label = HudStyle.text("RICHER GROUND ×%d" % mult, 54, Color("ffe08a"), "caps_bold")
	_label.add_theme_color_override("font_outline_color", Color(0.12, 0.05, 0.02, 0.95))
	_label.add_theme_constant_override("outline_size", 14)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_label.anchor_top = 0.24
	_label.anchor_bottom = 0.24
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func _process(delta: float) -> void:
	_age += delta
	var left := Tuning.RUN_RICHER_SHOW_S - _age
	_label.modulate.a = clampf(minf(_age * 5.0, left), 0.0, 1.0)
	if left <= 0.0:
		queue_free()
