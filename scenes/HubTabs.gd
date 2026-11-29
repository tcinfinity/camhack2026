class_name HubTabs
extends HBoxContainer
## The hub's tab row (CB-003 §1.1), the same on every hub page.

signal pressed(tab: String)

const TABS: Array[String] = ["globe", "base", "upgrades", "logistics", "loadout"]

var _buttons := {}  # tab -> Button


func _init() -> void:
	add_theme_constant_override("separation", 28)
	position = Vector2(HudStyle.INSET, 64.0)  # below the settings hint
	for tab in TABS:
		var b := Button.new()
		b.name = tab
		b.text = tab.to_upper()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", HudStyle.font("caps_bold", 18))
		b.pressed.connect(func() -> void: pressed.emit(tab))
		_buttons[tab] = b
		add_child(b)
	show_active("globe")


func button(tab: String) -> Button:
	return _buttons.get(tab)


## CB-005: no UPGRADES before the base opens (the first lumenite).
func show_active(active: String) -> void:
	_buttons["upgrades"].visible = Buildings.open()
	for tab: String in _buttons:
		_buttons[tab].add_theme_color_override("font_color", HudStyle.CYAN if tab == active else HudStyle.TEXT)
