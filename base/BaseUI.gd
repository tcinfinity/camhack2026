extends Control
## The BASE view's HUD (CB-003 §1.1): tabs on top, the building card on the
## right, stores bottom-left, Houston bottom-centre. Owner: WS-1.

signal tab_pressed(tab: String)

const TABS: Array[String] = ["globe", "base", "upgrades", "loadout"]
const NAMES := {"iron": "Iron", "ice": "Ice", "lumenite": "Lumenite", "rare": "Rare ore", "echo_shards": "Echo shards"}
const CARD_W := 400.0

var build_button: Button
var selected := ""
var tab := "base"
var _card: PanelContainer
var _lines: VBoxContainer
var _upgrades: PanelContainer
var _upgrade_lines: VBoxContainer
var _stores: VBoxContainer
var _houston: Label
var _said: PackedStringArray = []
var _tabs := {}  # tab -> Button


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_tabs()
	_card = _panel(Control.PRESET_CENTER_RIGHT, CARD_W)
	_lines = _card.get_child(0).get_child(0)
	build_button = Button.new()
	build_button.focus_mode = Control.FOCUS_NONE
	build_button.add_theme_font_override("font", HudStyle.font("caps_bold", 18))
	build_button.add_theme_color_override("font_color", HudStyle.CYAN)
	build_button.add_theme_stylebox_override("normal", HudStyle.panel(HudStyle.CYAN))
	build_button.add_theme_stylebox_override("hover", HudStyle.panel(HudStyle.CYAN, Color(HudStyle.CYAN, 0.18)))
	build_button.add_theme_stylebox_override("disabled", HudStyle.panel())
	build_button.pressed.connect(func() -> void: Buildings.build(selected))
	_card.get_child(0).add_child(build_button)
	_upgrades = _panel(Control.PRESET_CENTER, 560.0)
	_upgrade_lines = _upgrades.get_child(0).get_child(0)
	_stores = VBoxContainer.new()
	_stores.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, int(HudStyle.INSET))
	_stores.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_stores)
	_houston = HudStyle.text("", 19, HudStyle.TEXT, "medium")
	_houston.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, int(HudStyle.INSET))
	_houston.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_houston.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_houston)


func select(id: String) -> void:
	selected = id
	tab = "base"
	refresh()


func show_tab(which: String) -> void:
	tab = which
	refresh()


## Rebuilds every panel from Buildings, Economy and Shipments.
func refresh() -> void:
	_card.visible = tab == "base" and selected != ""
	_upgrades.visible = tab == "upgrades"
	for which: String in _tabs:
		_tabs[which].add_theme_color_override("font_color", HudStyle.CYAN if which == tab else HudStyle.TEXT)
	if _card.visible:
		_fill_card()
	if _upgrades.visible:
		_fill_upgrades()
	_fill_stores()
	for id: String in Buildings.take_finished():
		_said.append("The %s is built." % Buildings.info(id).get("name", id))
	var line := " ".join(_said)
	if line == "":
		var goal := StoryDirector.next_goal()
		line = goal if goal != "" else "Pick a building. Work finishes after your next run."
	_houston.text = "%s  ·  %s" % [Strings.MISSION_CONTROL, line]


func _fill_card() -> void:
	_clear(_lines)
	var spec := Buildings.info(selected)
	var tiers: Array = spec["tiers"]
	var built := Buildings.tier(selected)
	var building := Buildings.pending().any(func(p: Dictionary) -> bool: return p["id"] == selected)
	_add(_lines, "Tier %d of %d" % [built, tiers.size()] if built > 0 else "Not built", 13, HudStyle.AMBER, "caps")
	_add(_lines, spec["name"], 30, HudStyle.TEXT, "bold")
	_add(_lines, spec.get("about", ""), HudStyle.SMALL, HudStyle.TEXT_DIM)
	if built > 0:
		_add(_lines, "Now: " + str(tiers[built - 1]["unlocks"]), 17)
		if tiers[built - 1].has("kbps"):
			_add(_lines, "Downlink %d kbps" % int(tiers[built - 1]["kbps"]), 17, HudStyle.AMBER)
	if built < tiers.size():
		var next: Dictionary = tiers[built]
		_add(_lines, "Next · tier %d" % (built + 1), 13, HudStyle.CYAN, "caps")
		_add(_lines, str(next["unlocks"]), 19, HudStyle.TEXT, "medium")
		var cost: Dictionary = {} if building else next.get("cost", {})  # paid already
		for r: String in cost:
			var have := GameState.echo_shards if r == "echo_shards" else Economy.amount(r)
			_add(_lines, "%s  %d  (you have %d)" % [NAMES.get(r, r), int(cost[r]), have], 17,
					HudStyle.TEXT_DIM if have >= int(cost[r]) else HudStyle.RED)
	for upgrade in Buildings.upgrades(selected):
		_add(_lines, "%s · %s" % [upgrade["name"], "Open" if upgrade["locked"] == "" else upgrade["locked"]],
				HudStyle.SMALL, HudStyle.GREEN if upgrade["locked"] == "" else HudStyle.TEXT_DIM)
	var check := Buildings.can_build(selected)
	if not check["ok"]:
		_add(_lines, check["reason"], 17, HudStyle.AMBER if building else HudStyle.RED)
	build_button.disabled = not check["ok"]
	build_button.text = "BUILD" if built == 0 else "UPGRADE"
	build_button.visible = built < tiers.size()


func _fill_upgrades() -> void:
	_clear(_upgrade_lines)
	_add(_upgrade_lines, "Upgrades", 26, HudStyle.TEXT, "bold")
	for table: String in ["chassis", "modules"]:
		_add(_upgrade_lines, "Chassis" if table == "chassis" else "Modules", 13, HudStyle.AMBER, "caps")
		for entry: Dictionary in Loadout.table(table).values():
			var locked := Buildings.requirement(entry.get("requires", {}))
			_add(_upgrade_lines, "%s · %s" % [entry["name"], "Open" if locked == "" else "LOCKED · " + locked],
					17, HudStyle.TEXT if locked == "" else HudStyle.TEXT_DIM)


func _fill_stores() -> void:
	_clear(_stores)
	_add(_stores, "Stores", 13, HudStyle.AMBER, "caps", true)
	for r: String in Economy.RESOURCES:
		_add(_stores, "%s %d" % [NAMES[r], Economy.amount(r)], 18, HudStyle.TEXT, "medium", true)
	_add(_stores, "Echo shards %d" % GameState.echo_shards, 18, HudStyle.TEXT, "medium", true)
	var transit := Shipments.in_transit().size()
	if transit > 0:
		_add(_stores, "Shipments in transit %d" % transit, 18, HudStyle.AMBER, "medium", true)


func _build_tabs() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	row.position = Vector2(HudStyle.INSET, 64.0)  # below the settings hint
	add_child(row)
	for which in TABS:
		var b := Button.new()
		b.name = which
		b.text = which.to_upper()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", HudStyle.font("caps_bold", 18))
		_tabs[which] = b
		b.pressed.connect(func() -> void:
			if which in ["base", "upgrades"]:
				show_tab(which)
			tab_pressed.emit(which))
		row.add_child(b)


## A panel holding a column whose first child is the text column.
func _panel(preset: Control.LayoutPreset, width: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.BORDER, HudStyle.PANEL_BG, 22.0))
	panel.custom_minimum_size.x = width
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, int(HudStyle.INSET))
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN if preset == Control.PRESET_CENTER_RIGHT else Control.GROW_DIRECTION_BOTH
	panel.visible = false
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.add_child(VBoxContainer.new())
	panel.add_child(column)
	add_child(panel)
	return panel


func _add(to: VBoxContainer, content: String, size: int, color := HudStyle.TEXT, kind := "label",
		floating := false) -> void:
	var l := HudStyle.text(content, size, color, kind) if floating else HudStyle.label(content, size, color, kind)
	if not floating:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = to.get_parent().get_parent().custom_minimum_size.x - 44.0
	to.add_child(l)


func _clear(box: VBoxContainer) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
