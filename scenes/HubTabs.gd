class_name HubTabs
extends HBoxContainer
## The hub's tab row (CB-003 §1.1), the same on every hub page.

signal pressed(tab: String)

const TABS: Array[String] = ["globe", "base", "upgrades", "logistics", "loadout"]
const PULSE_S := 1.1
const PlotMarks := preload("res://base/PlotMarks.gd")

var _buttons := {}  # tab -> Button
var _active := "globe"
var _pulse: Tween


func _init() -> void:
	add_theme_constant_override("separation", 6)
	position = Vector2(HudStyle.INSET, 64.0)  # below the settings hint
	for tab in TABS:
		var b := Button.new()
		b.name = tab
		b.text = tab.capitalize()
		b.focus_mode = Control.FOCUS_NONE
		HudStyle.menu_button(b, 17, HudStyle.TEXT, false, 10.0)
		b.pressed.connect(func() -> void: pressed.emit(tab))
		_buttons[tab] = b
		add_child(b)
	_buttons["logistics"].draw.connect(_draw_new_flag)
	_buttons["base"].draw.connect(_draw_news)
	show_active("globe")


func button(tab: String) -> Button:
	return _buttons.get(tab)


func _enter_tree() -> void:
	Buildings.building_changed.connect(_on_building_changed)
	Economy.changed.connect(_buttons["base"].queue_redraw)
	show_active(_active)


func _exit_tree() -> void:
	Buildings.building_changed.disconnect(_on_building_changed)
	Economy.changed.disconnect(_buttons["base"].queue_redraw)


## CB-005: no UPGRADES before the base opens (the first lumenite), and no
## LOGISTICS before the Return Launcher can send anything.
func show_active(active: String) -> void:
	_active = active
	_buttons["base"].queue_redraw()
	_buttons["upgrades"].visible = Buildings.open()
	_buttons["logistics"].visible = Buildings.unlocked("return_launch")
	for tab: String in _buttons:
		var b: Button = _buttons[tab]
		b.add_theme_color_override("font_color", HudStyle.INK if tab == active else HudStyle.TEXT)
		var box: StyleBoxFlat = b.get_theme_stylebox("hover").duplicate()
		box.draw_center = tab == active
		box.border_color = Color.TRANSPARENT
		b.add_theme_stylebox_override("normal", box)
	_set_pulse(active != "logistics" and _buttons["logistics"].visible and LogisticsTutorial.wanted())


## True while the new LOGISTICS tab is calling for attention.
func pulsing() -> bool:
	return _pulse != null


func _set_pulse(on: bool) -> void:
	if on == pulsing() or not is_inside_tree():
		return
	var tab: Button = _buttons["logistics"]
	tab.queue_redraw()
	if not on:
		_pulse.kill()
		_pulse = null
		tab.modulate = Color.WHITE
		return
	_pulse = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(tab, "modulate:a", 0.5, PULSE_S * 0.5)
	_pulse.tween_property(tab, "modulate:a", 1.0, PULSE_S * 0.5)


## An amber underline and NEW tag on the tab while it pulses.
func _draw_new_flag() -> void:
	if not pulsing():
		return
	var tab: Button = _buttons["logistics"]
	tab.draw_rect(Rect2(0.0, tab.size.y + 1.0, tab.size.x, 2.0), HudStyle.AMBER)
	var tag := Rect2(tab.size.x - 34.0, -15.0, 34.0, 14.0)
	tab.draw_rect(tag, HudStyle.AMBER)
	tab.draw_string(HudStyle.font("caps_bold"), tag.position + Vector2(0.0, 11.5), "NEW",
			HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 11, Color("140d04"))


## A glowing "!" on Base while something new can be built there.
func _draw_news() -> void:
	if _active == "base" or not Buildings.any_fresh():
		return
	var tab: Button = _buttons["base"]
	var box := Rect2(tab.size.x - 8.0, -8.0, 16.0, 16.0)
	for ring in 4:
		tab.draw_rect(box.grow(1.5 + ring * 2.0), Color(PlotMarks.NEON, 0.2 - ring * 0.045), false, 2.0)
	tab.draw_rect(box, Color(0.03, 0.045, 0.06))
	tab.draw_rect(box, PlotMarks.NEON, false, 1.5)
	tab.draw_rect(Rect2(box.get_center() + Vector2(-1.5, -5.0), Vector2(3.0, 6.5)), PlotMarks.NEON)
	tab.draw_rect(Rect2(box.get_center() + Vector2(-1.5, 3.0), Vector2(3.0, 2.5)), PlotMarks.NEON)


func _on_building_changed(_id: String, _tier: int) -> void:
	show_active(_active)
