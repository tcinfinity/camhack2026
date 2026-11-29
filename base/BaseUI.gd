extends Control
## The BASE view's HUD (CB-003 §1.1, CB-005): tabs on top, a tag over the plot
## pointed at with its BUILD button, the fan of buildings that fit it, stores
## bottom-left, Houston bottom-centre. Nothing can be pointed at until the base
## is open (Buildings.open()). Owner: WS-1.

signal tab_pressed(tab: String)
## The selection or the previewed building changed: Base lights the plot.
signal pointed

const TAG_W := 320.0
const CARD_W := 250.0
const CYCLE_S := 1.4   # the fan shows each option in turn until one is picked
const TOP := 112.0     # below the hub tabs
const BOTTOM := 84.0   # above Houston's line

## plot -> screen position of the top of what stands there (Base sets it).
var anchor: Callable
var selected := ""     # a plot id (BaseArt.PLOTS)
var tab := "base"
var menu_open := false
var choices: Array[String] = []  # building ids in the fan
var focus := 0
var engaged := false   # the player has picked or stepped: stop cycling
var tag: PanelContainer
var menu: VBoxContainer
var cards: Array[PanelContainer] = []
var build_button: Button
var confirm_button: Button
var back_button: Button
var tabs: HubTabs  # the hub hides this and shows its own
var _tag_lines: VBoxContainer
var _card_row: HBoxContainer
var _reason: Label
var _cycle := 0.0
var _upgrades: PanelContainer
var _upgrade_lines: VBoxContainer
var _stores: VBoxContainer
var _houston: Label
var _said: PackedStringArray = []


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs = HubTabs.new()
	tabs.pressed.connect(func(which: String) -> void:
		if which in ["base", "upgrades"]:
			show_tab(which)
		tab_pressed.emit(which))
	add_child(tabs)
	_build_tag()
	_build_menu()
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


## Points at a plot.
func select(plot: String) -> void:
	if plot != selected:
		menu_open = false
	selected = plot
	tab = "base"
	refresh()


func show_tab(which: String) -> void:
	tab = which if Buildings.open() else "base"
	menu_open = false
	refresh()


## BUILD / UPGRADE: fans out what can go on the selected plot.
func open_menu() -> void:
	if menu_open or not tag.visible or not build_button.visible or build_button.disabled:
		return
	var standing := Buildings.on_plot(selected)
	choices = Buildings.options(selected)
	if standing != "":
		choices = [standing]
	if choices.is_empty():
		return
	menu_open = true
	focus = 0
	engaged = false
	_cycle = 0.0
	Audio.sfx("click")
	refresh()
	for i in cards.size():  # they fan in one after another
		cards[i].modulate.a = 0.0
		create_tween().tween_property(cards[i], "modulate:a", 1.0, 0.18).set_delay(0.07 * i)


func close_menu() -> void:
	menu_open = false
	refresh()


## Previews choice `i` and stops the cycling.
func choose(i: int) -> void:
	if not menu_open or i < 0 or i >= choices.size():
		return
	engaged = true
	focus = i
	_mark_focus()


func step(by: int) -> void:
	choose(posmod(focus + by, maxi(choices.size(), 1)))


## Starts building the previewed choice on the selected plot.
func confirm() -> void:
	if not menu_open or not Buildings.can_build(choices[focus])["ok"]:
		return
	var id := choices[focus]
	menu_open = false
	Audio.sfx("upload")
	if Buildings.tier(id) == 0:
		Buildings.build_on(id, selected)
	else:
		Buildings.build(id)
	refresh()


## The building shown as a hologram, "" when the fan is shut.
func preview_id() -> String:
	return choices[focus] if menu_open else ""


## Rebuilds every panel from Buildings, Economy and Shipments.
func refresh() -> void:
	var open := Buildings.open()
	var on_base := tab == "base" and selected != "" and open
	menu_open = menu_open and on_base
	tag.visible = on_base and not menu_open
	menu.visible = menu_open
	_upgrades.visible = tab == "upgrades"
	tabs.show_active(tab)
	if tag.visible:
		_fill_tag()
	if menu_open:
		_fill_menu()
	if _upgrades.visible:
		_fill_upgrades()
	_fill_stores()
	for id: String in Buildings.take_finished():
		_said.append("The %s is built." % Buildings.info(id).get("name", id))
	var line := " ".join(_said)
	if line == "":
		var goal := "" if GameState.demo_mode else StoryDirector.next_goal()  # --demo never moves it
		line = goal if goal != "" else "Point at a plot to build. Work finishes after your next run."
	if not open:
		line = StoryText.text("radio", "base_locked")
	_houston.text = "%s  ·  %s" % [Strings.MISSION_CONTROL, line]
	_place()
	pointed.emit()


func _process(delta: float) -> void:
	if menu_open and not engaged and choices.size() > 1:
		_cycle += delta
		if _cycle >= CYCLE_S:
			_cycle = 0.0
			focus = (focus + 1) % choices.size()
			_mark_focus()
	_place()


## The tag sits over its plot; the fan docks in the half of the screen away from it.
func _place() -> void:
	if selected == "" or not anchor.is_valid() or not (tag.visible or menu.visible):
		return
	var at: Vector2 = anchor.call(selected)
	var box: Control = tag if tag.visible else menu
	box.size = box.get_combined_minimum_size()
	var x := clampf(at.x - box.size.x * 0.5, HudStyle.INSET, maxf(size.x - box.size.x - HudStyle.INSET, HudStyle.INSET))
	var y := at.y - box.size.y - 14.0
	if box == menu:
		y = TOP if at.y > size.y * 0.5 else size.y - box.size.y - BOTTOM
	box.position = Vector2(x, clampf(y, TOP, maxf(size.y - box.size.y - BOTTOM, TOP)))


func _build_tag() -> void:
	tag = PanelContainer.new()
	tag.add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.CYAN, HudStyle.PANEL_BG, 14.0))
	tag.visible = false
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_tag_lines = VBoxContainer.new()
	column.add_child(_tag_lines)
	build_button = _button(open_menu)
	column.add_child(build_button)
	tag.add_child(column)
	add_child(tag)


func _build_menu() -> void:
	menu = VBoxContainer.new()
	menu.add_theme_constant_override("separation", 10)
	menu.visible = false
	_card_row = HBoxContainer.new()
	_card_row.add_theme_constant_override("separation", 12)
	_card_row.alignment = BoxContainer.ALIGNMENT_CENTER
	menu.add_child(_card_row)
	_reason = HudStyle.text("", 17, HudStyle.RED, "medium")
	_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(_reason)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 12)
	confirm_button = _button(confirm)
	back_button = _button(close_menu)
	back_button.text = "BACK"
	bar.add_child(confirm_button)
	bar.add_child(back_button)
	menu.add_child(bar)
	add_child(menu)


func _button(action: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE  # Base drives the keys
	b.add_theme_font_override("font", HudStyle.font("caps_bold", 18))
	b.add_theme_color_override("font_color", HudStyle.CYAN)
	b.add_theme_stylebox_override("normal", HudStyle.panel(HudStyle.CYAN))
	b.add_theme_stylebox_override("hover", HudStyle.panel(HudStyle.CYAN, Color(HudStyle.CYAN, 0.18)))
	b.add_theme_stylebox_override("disabled", HudStyle.panel())
	b.pressed.connect(action)
	return b


func _fill_tag() -> void:
	_clear(_tag_lines)
	var id := Buildings.on_plot(selected)
	if id == "":
		var fit := Buildings.options(selected).size()
		_add(_tag_lines, "Empty plot", 24, HudStyle.TEXT, "bold")
		_add(_tag_lines, "%d building%s fit%s here" % [fit, "" if fit == 1 else "s", "s" if fit == 1 else ""],
				HudStyle.SMALL, HudStyle.TEXT_DIM)
		build_button.text = "BUILD"
		build_button.visible = fit > 0
		build_button.disabled = false
		return
	var spec := Buildings.info(id)
	var tiers: Array = spec["tiers"]
	var built := Buildings.tier(id)
	var building := Buildings.pending().any(func(p: Dictionary) -> bool: return p["id"] == id)
	_add(_tag_lines, "Tier %d of %d" % [built, tiers.size()] if built > 0 else "Not built", 13, HudStyle.AMBER, "caps")
	_add(_tag_lines, spec["name"], 24, HudStyle.TEXT, "bold")
	if built > 0:
		_add(_tag_lines, str(tiers[built - 1]["unlocks"]), 17)
		if tiers[built - 1].has("kbps"):
			_add(_tag_lines, "Downlink %d kbps" % int(tiers[built - 1]["kbps"]), 17, HudStyle.AMBER)
	for upgrade in Buildings.upgrades(id):
		_add(_tag_lines, "%s · %s" % [upgrade["name"], "Open" if upgrade["locked"] == "" else upgrade["locked"]],
				HudStyle.SMALL, HudStyle.GREEN if upgrade["locked"] == "" else HudStyle.TEXT_DIM)
	if building:
		_add(_tag_lines, "Under construction · ready after your next run", 17, HudStyle.AMBER)
	elif built >= tiers.size():
		_add(_tag_lines, "Fully built", 17, HudStyle.GREEN)
	build_button.text = "UPGRADE"
	build_button.visible = built < tiers.size()
	build_button.disabled = building


func _fill_menu() -> void:
	_clear(_card_row)
	cards.clear()
	for i in choices.size():
		var card := _card(choices[i])
		card.mouse_entered.connect(choose.bind(i))
		card.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				choose(i))
		cards.append(card)
		_card_row.add_child(card)
	_mark_focus()


## Name, what the next tier gives, and its cost as numbers and resource icons.
func _card(id: String) -> PanelContainer:
	var spec := Buildings.info(id)
	var built := Buildings.tier(id)
	var next: Dictionary = spec["tiers"][mini(built, (spec["tiers"] as Array).size() - 1)]
	var card := PanelContainer.new()
	card.custom_minimum_size.x = CARD_W
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(column)
	_add(column, "Tier %d" % (built + 1) if built > 0 else "New", 13, HudStyle.AMBER, "caps", false, CARD_W)
	_add(column, spec["name"], 22, HudStyle.TEXT, "bold", false, CARD_W)
	_add(column, str(next["unlocks"]), 16, HudStyle.TEXT, "label", false, CARD_W)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cost: Dictionary = next.get("cost", {})
	for r: String in cost:
		var have := GameState.echo_shards if r == "echo_shards" else Economy.amount(r)
		row.add_child(HudStyle.label(str(int(cost[r])), 20,
				HudStyle.TEXT if have >= int(cost[r]) else HudStyle.RED, "mono_bold"))
		row.add_child(ResourceIcon.make("echo_shard" if r == "echo_shards" else r, 20))
		var gap := Control.new()
		gap.custom_minimum_size.x = 6.0
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(gap)
	column.add_child(row)
	return card


func _mark_focus() -> void:
	for i in cards.size():
		var on := i == focus
		cards[i].add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.CYAN if on else HudStyle.BORDER,
				Color(0.05, 0.16, 0.2, 0.9) if on else HudStyle.PANEL_BG, 14.0))
	var id := choices[focus]
	var check := Buildings.can_build(id)
	_reason.text = check["reason"]
	_reason.visible = not check["ok"]
	confirm_button.disabled = not check["ok"]
	confirm_button.text = "%s %s" % ["BUILD" if Buildings.tier(id) == 0 else "UPGRADE",
			str(Buildings.info(id)["name"]).to_upper()]
	pointed.emit()


func _fill_upgrades() -> void:
	_clear(_upgrade_lines)
	_add(_upgrade_lines, "Upgrades", 26, HudStyle.TEXT, "bold", false, 560.0)
	for table: String in ["chassis", "modules"]:
		_add(_upgrade_lines, "Chassis" if table == "chassis" else "Modules", 13, HudStyle.AMBER, "caps", false, 560.0)
		for entry: Dictionary in Loadout.table(table).values():
			var locked := Buildings.requirement(entry.get("requires", {}))
			_add(_upgrade_lines, "%s · %s" % [entry["name"], "Open" if locked == "" else "LOCKED · " + locked],
					17, HudStyle.TEXT if locked == "" else HudStyle.TEXT_DIM, "label", false, 560.0)


func _fill_stores() -> void:
	_clear(_stores)
	_add(_stores, "Stores", 13, HudStyle.AMBER, "caps", true)
	for r: String in Economy.RESOURCES:
		_add(_stores, "%s %d" % [Economy.NAMES[r], Economy.amount(r)], 18, HudStyle.TEXT, "medium", true)
	_add(_stores, "Echo shards %d" % GameState.echo_shards, 18, HudStyle.TEXT, "medium", true)
	var transit := Shipments.in_transit().size()
	if transit > 0:
		_add(_stores, "Shipments in transit %d" % transit, 18, HudStyle.AMBER, "medium", true)


## A panel holding a column whose first child is the text column.
func _panel(preset: Control.LayoutPreset, width: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.BORDER, HudStyle.PANEL_BG, 22.0))
	panel.custom_minimum_size.x = width
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, int(HudStyle.INSET))
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.visible = false
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.add_child(VBoxContainer.new())
	panel.add_child(column)
	add_child(panel)
	return panel


func _add(to: VBoxContainer, content: String, size: int, color := HudStyle.TEXT, kind := "label",
		floating := false, width := TAG_W) -> void:
	var l := HudStyle.text(content, size, color, kind) if floating else HudStyle.label(content, size, color, kind)
	if not floating:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = width - 30.0
	to.add_child(l)


func _clear(box: BoxContainer) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
