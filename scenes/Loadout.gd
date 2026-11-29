class_name LoadoutScreen
extends Control
## Fitting out before a surface run or deep dig (CB-002 §3): chassis, modules
## and (digs) consumables from Loadout.table, the total against what is in store,
## the expected run length and the unbanked-cargo warning. LAUNCH pays with
## Loadout.buy() and emits `launch`; BACK emits `back`. Owner: D.
## CB-003 §1.2: anything not owned whose building is missing is locked with the
## requirement. Surface runs also offer the armoury's weapons (modules marked
## "weapon"), locked until their buildings stand. Not in --demo.
##
## The Mars scene with the turning rover (RoverPreview) is the whole background;
## the picks are translucent LoadoutCards over it, as words float on Results.
##
## Set `site_id` and `kind` before adding it to the tree.
## Run alone: tools/godot.sh --path . res://scenes/Loadout.tscn [-- --loadout-kind=dig]
## Capture:   ... -- --capture=out/loadout.png --capture-after=1 [--loadout-sample]
##            [--loadout-fit=hauler,shield,cannon_id,echo_probe] (wears these)

signal launch(site_id: String, kind: String)
signal back

const BG_TOP := Color("0a0f1a")
const BG_BOTTOM := Color("03050a")
const COLUMN_W := 320.0
## Where the rover sits: centred in what the two columns leave, above the summary.
const ROVER_AT := Vector2(0.715, 0.47)
const UNBANKED_WARNING := "Unbanked cargo is lost if the rover is destroyed"
## stat key -> how a module's bonus reads
const BONUS_TEXT := {"shield": "absorbs an impact", "cargo": "cargo +%d", "battery": "battery +%d",
		"sensors": "better sensors", "camera_tier": "camera Mk II", "recall": "faster recall"}

var site_id := "deep_canyon"
var kind := "run"  ## "run" (surface run) | "dig" (deep dig)

var _buttons := {}  # id -> Button
var _counts := {}   # consumable id -> Label
var _rows := {}     # consumable id -> LoadoutCard
var _store: ResourceStrip
var _stats: Label
var _estimate: Label
var _cost: CostRow
var _shortfall: Label
var _preview: RoverPreview
var _done := false
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if get_tree().current_scene == self:
		_standalone_args()
	_drop_what_cannot_be_taken()
	_preview = RoverPreview.new()
	_preview.subject_at = ROVER_AT
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_preview)
	_build()
	Loadout.changed.connect(_refresh)
	Economy.changed.connect(_refresh)
	_refresh()


func _process(delta: float) -> void:
	_t += delta
	if GameState.has_arg("--autoplay") and _t >= Tuning.LOADOUT_AUTO_S:
		proceed()


## Why `id` cannot be picked: the buildings it needs, or "". Owned things stay.
static func lock_reason(table: String, id: String) -> String:
	return "" if Loadout.owns(id) else Buildings.requirement(Loadout.table(table)[id].get("requires", {}))


## A button by id: "launch", "back", "chassis/<id>", "module/<id>",
## "consumable/<id>/add" | "/remove". Null if not on screen.
func button(id: String) -> Button:
	return _buttons.get(id)


## The turning 3D rover.
func preview() -> RoverPreview:
	return _preview


## The row of a consumable (its icon, price and state). Null if not on screen.
func consumable_card(id: String) -> LoadoutCard:
	return _rows.get(id)


## Pays for the loadout and emits `launch`. False if it cannot be afforded, or
## the screen has already launched.
func confirm() -> bool:
	if _done or not Loadout.buy():
		return false
	_done = true
	Audio.sfx("upload")
	launch.emit(site_id, kind)
	return true


## F1 / Shift+Enter and --autoplay: always moves on, dropping to the free Scrap
## Bot if the chosen craft cannot be paid for.
func proceed() -> void:
	if not _done and not Economy.can_afford(Loadout.cost()):
		Loadout.from_dict({})
	confirm()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		confirm()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back.emit()


## "Iron 30 · Ice 10", or "Free".
static func price(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for r: String in Economy.RESOURCES:
		if int(cost.get(r, 0)) > 0:
			parts.append("%s %d" % [Globe.RESOURCE_NAMES[r], int(cost[r])])
	return "Free" if parts.is_empty() else " · ".join(parts)


## The dark mission-control backdrop, behind the hub and the lost-rover results.
static func backdrop() -> Control:
	var grad := Gradient.new()
	grad.set_color(0, BG_TOP)
	grad.set_color(1, BG_BOTTOM)
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	var bg := TextureRect.new()
	bg.texture = tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bg


# --- building -------------------------------------------------------------------

## Takes off picks that are locked, and (only a run offers weapons, so elsewhere
## it could not be taken off) an unpaid weapon on a dig.
func _drop_what_cannot_be_taken() -> void:
	if lock_reason("chassis", Loadout.chassis) != "":
		Loadout.set_chassis(Loadout.FREE_CHASSIS)
	for id: String in Loadout.modules.duplicate():
		var stray: bool = kind != "run" and Loadout.table("modules")[id].get("weapon", false) \
				and not Loadout.owns(id)
		if stray or lock_reason("modules", id) != "":
			Loadout.toggle_module(id)

func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(HudStyle.INSET))
	add_child(margin)
	var page := _vbox(18)
	margin.add_child(page)

	var head := _vbox(2)
	head.add_child(HudStyle.text("Mars · Base", 13, HudStyle.AMBER, "caps"))
	var mission := "Deep dig" if kind == "dig" else "Surface run"
	var site_name: String = SiteCatalog.site(site_id).get("name", site_id.capitalize())
	head.add_child(HudStyle.text("%s · %s" % [mission, site_name], 32, HudStyle.TEXT, "bold"))
	var store := HBoxContainer.new()
	store.add_theme_constant_override("separation", 16)
	store.add_child(HudStyle.text("In store", 17, HudStyle.TEXT))
	_store = ResourceStrip.new(HudStyle.TEXT)
	store.add_child(_store)
	head.add_child(store)
	page.add_child(head)

	# two list columns; the rover shows to their right, the summary under it
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(columns)
	var first := _vbox(16)
	var second := _vbox(16)
	columns.add_child(first)
	columns.add_child(second)
	first.add_child(_chassis_column())
	second.add_child(_module_column())
	if kind == "run" and not GameState.demo_mode:
		first.add_child(_weapon_column())
		var earth := EarthSupport.block(COLUMN_W)
		if earth != null:
			second.add_child(earth)
	# Consumables are for digs, but anything still carried is in the price.
	if kind == "dig":
		first.add_child(_consumable_column())
	elif not Loadout.consumables.is_empty():
		second.add_child(_consumable_column())
	var right := _vbox(0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_END
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_summary())
	columns.add_child(right)

	var foot := HBoxContainer.new()
	foot.add_child(_glass(_text_button("back", "Back · esc", HudStyle.TEXT, back.emit), LoadoutCard.EDGE))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gap)
	foot.add_child(_glass(_text_button("launch", "Launch · space", HudStyle.CYAN, confirm), HudStyle.CYAN))
	page.add_child(foot)


func _chassis_column() -> Control:
	var col := _column("Chassis")
	var table := Loadout.table("chassis")
	for id: String in table:
		var stats: Dictionary = table[id]["stats"]
		var line := "hull %d · cargo %d · battery %d · camera Mk %s" % [stats["hull"], stats["cargo"],
				stats["battery"], _mk(stats["camera_tier"])]
		col.add_child(_card("chassis/" + id, "chassis", table[id]["name"], line,
				Loadout.set_chassis.bind(id), false))
	return col


func _module_column() -> Control:
	var col := _column("Modules")
	var table := Loadout.table("modules")
	for id: String in table:
		if table[id].get("weapon", false):
			continue
		var bonus := PackedStringArray()
		var add: Dictionary = table[id]["stats"]
		for key: String in add:
			var line: String = BONUS_TEXT.get(key, key)
			bonus.append(line % int(add[key]) if "%d" in line else line)
		col.add_child(_card("module/" + id, "modules", table[id]["name"], ", ".join(bonus),
				Loadout.toggle_module.bind(id)))
	return col


func _weapon_column() -> Control:
	var col := _column("Weapons")
	var table := Loadout.table("modules")
	for id: String in table:
		if table[id].get("weapon", false):
			col.add_child(_card("module/" + id, "modules", table[id]["name"], "",
					Loadout.toggle_module.bind(id)))
	return col


func _consumable_column() -> Control:
	var col := _column("Consumables · %d slots" % Tuning.LOADOUT_CONSUMABLE_SLOTS)
	var table := Loadout.table("consumables")
	for id: String in table:
		if kind != "dig" and not Loadout.consumables.has(id):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# pressing the card adds one on a dig; elsewhere it can only come off
		var about := LoadoutCard.new(id, table[id]["name"], "", COLUMN_W - 104.0, false)
		about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		about.tooltip_text = table[id]["text"]
		about.pressed.connect(_carry.bind(id, 1 if kind == "dig" else -1))
		_rows[id] = about
		row.add_child(about)
		row.add_child(_step("consumable/%s/remove" % id, "−", HudStyle.TEXT, _carry.bind(id, -1)))
		var count := HudStyle.text("0", 20, HudStyle.TEXT, "mono")
		count.custom_minimum_size.x = 18.0
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_counts[id] = count
		row.add_child(count)
		if kind == "dig":
			row.add_child(_step("consumable/%s/add" % id, "+", HudStyle.CYAN, _carry.bind(id, 1)))
		col.add_child(row)
	return col


func _step(id: String, sign_text: String, color: Color, action: Callable) -> Button:
	var b := _glass(_text_button(id, sign_text, color, action), LoadoutCard.EDGE, 4.0)
	b.custom_minimum_size = Vector2(32.0, 0.0)
	return b


## Under the rover: the craft, its price, and the risk.
func _summary() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", LoadoutCard.style())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	panel.add_child(row)
	row.add_theme_constant_override("separation", 24)
	var craft := _summary_part(row, "This craft", 1.2)
	_stats = _wrapped("", 17, HudStyle.TEXT)
	craft.add_child(_stats)
	_estimate = _wrapped("", HudStyle.SMALL, HudStyle.TEXT_DIM)
	_estimate.visible = kind == "run"
	craft.add_child(_estimate)
	var total := _summary_part(row, "Total cost", 1.0)
	_cost = CostRow.new(20)
	total.add_child(_cost)
	_shortfall = _wrapped("", HudStyle.SMALL, HudStyle.RED)
	total.add_child(_shortfall)
	var risk := _summary_part(row, "Risk", 1.2)
	risk.add_child(_wrapped(UNBANKED_WARNING, 19, HudStyle.AMBER))
	risk.add_child(_wrapped("A lost rover takes its paid modules and chassis with it. "
			+ "The Scrap Bot is always free.", HudStyle.SMALL, HudStyle.TEXT_DIM))
	return panel


func _summary_part(row: HBoxContainer, title: String, share: float) -> VBoxContainer:
	var part := _vbox(4)
	part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	part.size_flags_stretch_ratio = share
	part.add_child(HudStyle.label(title, 13, HudStyle.CYAN, "caps_bold"))
	row.add_child(part)
	return part


func _refresh() -> void:
	_store.show_stock(Economy.inventory())
	_preview.show_loadout(Loadout.chassis, Loadout.modules, Loadout.consumables)

	for id: String in _buttons:
		if id.begins_with("chassis/") or id.begins_with("module/"):
			_refresh_card(id)
	var carried := 0
	for id: String in Loadout.consumables:
		carried += int(Loadout.consumables[id])
	for id: String in _counts:
		var n := int(Loadout.consumables.get(id, 0))
		_counts[id].text = "%d" % n
		_buttons["consumable/%s/remove" % id].disabled = n == 0
		if kind == "dig":
			_buttons["consumable/%s/add" % id].disabled = carried >= Tuning.LOADOUT_CONSUMABLE_SLOTS
		_refresh_consumable(id, n)

	var s := Loadout.stats()
	_stats.text = "%s\nhull %d · cargo %d · battery %d\ncamera Mk %s%s" % [
		Loadout.table("chassis")[Loadout.chassis]["name"], s["hull"], s["cargo"], s["battery"],
		_mk(s["camera_tier"]), " · shield" if int(s.get("shield", 0)) > 0 else ""]
	var seconds := float(s["battery"]) * Tuning.LOADOUT_DRIVE_S_PER_BATTERY
	var top := clampi(int(s.get("speed_max", 3)), 1, Tuning.RUN_SPEEDS.size()) - 1
	var cruise: float = Tuning.RUN_SPEEDS[mini(Tuning.RUN_START_STEP, top)]
	_estimate.text = "Expected run: about %d s, %.1f km at cruise" % [seconds, seconds * cruise / 1000.0]

	var cost := Loadout.cost()
	var missing := {}
	for r: String in cost:
		if int(cost[r]) > Economy.amount(r):
			missing[r] = int(cost[r]) - Economy.amount(r)
	var red: Array[String] = []
	red.assign(missing.keys())
	_cost.show_cost(cost, red)
	_shortfall.visible = not missing.is_empty()
	_shortfall.text = "Need %s more" % price(missing).replace(" · ", ", ")
	_buttons["launch"].disabled = not missing.is_empty()


## A chassis or module card's price and state against the store.
func _refresh_card(button_id: String) -> void:
	var card: LoadoutCard = _buttons[button_id]
	if card.state == "locked":
		return
	var id := button_id.get_slice("/", 1)
	var is_chassis := button_id.begins_with("chassis/")
	var table := Loadout.table("chassis" if is_chassis else "modules")
	var own_cost: Dictionary = {} if Loadout.owns(id) else table[id]["cost"]
	var selected := id == Loadout.chassis if is_chassis else id in Loadout.modules
	# what the rest of the loadout already asks of the store
	var rest := Loadout.cost()
	var replaced := Loadout.chassis if is_chassis else (id if selected else "")
	if replaced != "" and not Loadout.owns(replaced):
		_take(rest, table[replaced]["cost"])
	var lacking := _lacking(own_cost, rest)
	var owned: bool = Loadout.owns(id) and not (table[id]["cost"] as Dictionary).is_empty()
	card.cost_row.show_cost(own_cost, lacking, "Owned" if owned else "Free")
	card.set_state("selected" if selected else ("open" if lacking.is_empty() else "unaffordable"))


## A consumable's price per piece, and whether one more could be paid for.
func _refresh_consumable(id: String, carried: int) -> void:
	var card: LoadoutCard = _rows[id]
	var unit: Dictionary = Loadout.table("consumables")[id]["cost"]
	var spare: bool = carried < int(Loadout.garage_dict()["consumables"].get(id, 0))
	var lacking := _lacking({} if spare else unit, Loadout.cost())
	card.cost_row.show_cost(unit, lacking)
	card.set_state("selected" if carried > 0 else ("open" if lacking.is_empty() else "unaffordable"))


## Resources of `cost` the store cannot cover on top of `already`.
static func _lacking(cost: Dictionary, already: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for r: String in Economy.RESOURCES:
		if int(cost.get(r, 0)) > 0 and int(already.get(r, 0)) + int(cost[r]) > Economy.amount(r):
			out.append(r)
	return out


static func _take(total: Dictionary, cost: Dictionary) -> void:
	for r: String in cost:
		total[r] = int(total.get(r, 0)) - int(cost[r])


func _carry(id: String, change: int) -> void:
	Loadout.set_consumable(id, int(Loadout.consumables.get(id, 0)) + change)


static func _mk(tier: Variant) -> String:
	return ["I", "II", "III", "IV"][clampi(int(tier), 1, 4) - 1]


static func _vbox(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box


func _column(title: String) -> VBoxContainer:
	var col := _vbox(6)
	col.custom_minimum_size.x = COLUMN_W
	col.add_child(HudStyle.text(title, 13, HudStyle.CYAN, "caps_bold"))
	return col


func _wrapped(content: String, size: int, color: Color) -> Label:
	var l := HudStyle.label(content, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## A chassis or module card, locked if its building is missing.
func _card(id: String, table: String, title: String, detail: String, action: Callable,
		inline := true) -> LoadoutCard:
	var item := id.get_slice("/", 1)
	var card := LoadoutCard.new(item, title, detail, COLUMN_W, inline)
	card.pressed.connect(action)
	var locked := lock_reason(table, item)
	if locked != "":
		card.lock(locked)
	_buttons[id] = card
	return card


## Gives a text button the screen's see-through panel.
func _glass(b: Button, edge: Color, margin := 12.0) -> Button:
	b.flat = false
	var box := LoadoutCard.style(LoadoutCard.GLASS, Color(edge, minf(edge.a, 0.7)))
	box.set_content_margin_all(margin)
	box.content_margin_left = margin * 1.6
	box.content_margin_right = margin * 1.6
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, box)
	return b


## A boxless text button in spaced caps, as on the hub.
func _text_button(id: String, content: String, color: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = content.to_upper()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", HudStyle.font("caps_bold", 17))
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", color)
	for state: String in ["font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, color.lightened(0.25))
	b.add_theme_color_override("font_disabled_color", Color(color, 0.3))
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.pressed.connect(action)
	_buttons[id] = b
	return b


## Captures and standalone runs only.
func _standalone_args() -> void:
	kind = GameState.arg_value("--loadout-kind", kind)
	if GameState.has_arg("--loadout-sample"):
		Economy.earn({"iron": 42, "ice": 17, "lumenite": 6, "rare": 1})
		Loadout.set_chassis("prospector")
		Loadout.toggle_module("cargo_bay")
		GameState.buildings = {"armoury": 1, "workshop": 1}  # some open, the rest locked
		Loadout.toggle_module("rover_cannon")
	var fit := GameState.arg_value("--loadout-fit")
	if fit != "":
		_wear_for_capture(fit.split(",", false))


## --loadout-fit: everything built and paid for, then the named chassis, modules
## and consumables picked.
func _wear_for_capture(ids: PackedStringArray) -> void:
	var lots := {}
	for r: String in Economy.RESOURCES:  # whatever the ores are called
		lots[r] = 400
	Economy.earn(lots)
	GameState.buildings = {"armoury": 3, "workshop": 3, "sensor_mast": 3, "optics_lab": 3,
			"water_plant": 3, "comms_array": 3}
	Loadout.from_dict({})
	if "earth" in ids:  # a delivery of everything
		GameState.story.merge({"earth_missiles": 4, "orbital_interceptor": true, "laser_array": true}, true)
		ids.remove_at(ids.find("earth"))
	for id in ids:
		if Loadout.table("chassis").has(id):
			Loadout.set_chassis(id)
		elif Loadout.table("modules").has(id):
			Loadout.toggle_module(id)
		else:
			Loadout.set_consumable(id, 1)
