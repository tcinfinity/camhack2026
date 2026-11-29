extends Control
## The hub's shipments panel (CB-003 §3): canisters in flight, each a slow amber
## packet between Mars and Earth, and what can be launched. Call refresh() after
## a run. Owner: WS-6.
##
## Run alone (N = next run): tools/godot.sh --path . res://logistics/ShipmentsPanel.tscn
## Capture:   ... -- --capture=out/shipments.png --capture-after=2

const WIDTH := 860.0
const ICON := 18
const LEG_TEXT := {"out": "TO EARTH", "processing": "ON EARTH", "back": "TO MARS"}

var _transit: VBoxContainer
var _offers: VBoxContainer
var _stores: HBoxContainer
var _ladder: HBoxContainer
var _sections := {}  # name -> [heading, list]


func _ready() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.BORDER, HudStyle.PANEL_BG, 24.0))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var column := _box(VBoxContainer.new(), 12)
	column.custom_minimum_size.x = WIDTH
	panel.add_child(column)
	column.add_child(HudStyle.label("EARTH LOGISTICS", 24, HudStyle.TEXT, "caps"))
	_stores = _box(HBoxContainer.new(), 20)
	column.add_child(_stores)
	_ladder = _box(HBoxContainer.new(), 10)
	_section(column, "arsenal", "EARTH ARSENAL", HudStyle.CYAN, _ladder)
	_transit = _box(VBoxContainer.new(), 14)
	_transit.name = "InTransit"
	_section(column, "transit", "IN TRANSIT", HudStyle.AMBER, _transit)
	column.add_child(HSeparator.new())
	_offers = _box(VBoxContainer.new(), 10)
	_section(column, "send", "SEND A CANISTER", HudStyle.CYAN, _offers)
	Shipments.shipment_arrived.connect(func(_items: Dictionary) -> void: refresh())
	Economy.changed.connect(refresh)
	if get_tree().current_scene == self:
		_sample()
	refresh()


## Screen rect of "arsenal", "transit" or "send" (heading included), or of the
## "propellant" in store.
func section(id: String) -> Rect2:
	if id == "propellant":  # the last of the stores
		return (_stores.get_child(-1) as Control).get_global_rect()
	var parts: Array = _sections[id]
	return (parts[0] as Control).get_global_rect().merge((parts[1] as Control).get_global_rect())


func _section(column: Container, id: String, title: String, color: Color, list: Container) -> void:
	var heading := HudStyle.label(title, HudStyle.LABEL, color, "caps")
	column.add_child(heading)
	column.add_child(list)
	_sections[id] = [heading, list]


func refresh() -> void:
	for box: Node in [_stores, _ladder, _transit, _offers]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var stock := Economy.inventory()
	stock["propellant"] = GameState.propellant
	for id: String in stock:
		_stores.add_child(_amount(id, stock[id]))
	var ladder: Array = Shipments.data()["ladder"]
	for i in ladder.size():
		_ladder.add_child(_rung(ladder[i], i + 1))
	var flying := Shipments.in_transit()
	if flying.is_empty():
		_transit.add_child(HudStyle.label("Nothing in flight.", HudStyle.SMALL, HudStyle.TEXT_DIM))
	for s in flying:
		_transit.add_child(_shipment(s))
	var batches := int(Shipments.data()["big_batches" if Buildings.unlocked("big_canisters") else "batches"])
	for id: String in Shipments.data()["recipes"]:
		if id in ladder:
			continue
		var once: bool = Shipments.data()["recipes"][id].get("once", false)
		for n in range(1, (1 if once else batches) + 1):
			_offers.add_child(_offer(id, n))


func _unhandled_key_input(event: InputEvent) -> void:
	if get_tree().current_scene == self and event.is_pressed() and (event as InputEventKey).physical_keycode == KEY_N:
		Shipments.advance()
		refresh()


## One step of the ladder: what Earth builds, where it stands, what it costs.
func _rung(id: String, step: int) -> PanelContainer:
	var recipe: Dictionary = Shipments.data()["recipes"][id]
	var state := rung_state(id)
	var color: Color = {"ready": HudStyle.GREEN, "flying": HudStyle.AMBER, "open": HudStyle.CYAN,
			"locked": HudStyle.TEXT_DIM}[state["kind"]]
	var card := PanelContainer.new()
	card.name = "rung_" + id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", HudStyle.panel(Color(color, 0.7), HudStyle.PANEL_BG, 10.0))
	var column := _box(VBoxContainer.new(), 6)
	card.add_child(column)
	column.add_child(HudStyle.label("%d · %s" % [step, recipe["name"]], HudStyle.SMALL + 2, HudStyle.TEXT, "medium"))
	column.add_child(_wrapped(recipe["about"], HudStyle.TEXT_DIM))
	column.add_child(_wrapped(state["text"], color))
	if recipe.get("once", false) and state["kind"] in ["ready", "flying"]:
		return card
	var cost := _box(HBoxContainer.new(), 10)
	var cargo := Shipments.payload_for(id)
	for r: String in cargo:
		cost.add_child(_amount(r, cargo[r]))
	cost.add_child(_amount("propellant", int(Shipments.data()["propellant"])))
	column.add_child(cost)
	var buttons := _box(HBoxContainer.new(), 8)
	var batches := 1 if recipe.get("once", false) or not Buildings.unlocked("big_canisters") \
			else int(Shipments.data()["big_batches"])
	for n in range(1, batches + 1):
		buttons.add_child(_launch_button(id, n))
	column.add_child(buttons)
	return card


## Where a rung stands: {kind: "ready" | "flying" | "open" | "locked", text}.
static func rung_state(id: String) -> Dictionary:
	if id == Shipments.MISSILES and Shipments.missiles() > 0:
		return {"kind": "ready", "text": "%d IN STOCK" % Shipments.missiles()}
	if EarthArsenal.owned(id) > 0 and id in EarthArsenal.IDS:
		return {"kind": "ready", "text": "IN ORBIT"}
	for s in Shipments.in_transit():
		if s["recipe"] == id:
			var left := int(s["total_left"])
			return {"kind": "flying", "text": "IN TRANSIT · %d RUN%s" % [left, "" if left == 1 else "S"]}
	var check := Shipments.can_send(Shipments.payload_for(id))
	return {"kind": "open", "text": "CAN SEND"} if check["ok"] else {"kind": "locked", "text": check["reason"]}


## One canister: name, payload, leg and runs left, and its packet on the way.
func _shipment(s: Dictionary) -> VBoxContainer:
	var row := _box(VBoxContainer.new(), 4)
	var line := _box(HBoxContainer.new(), 14)
	line.add_child(_name_label(s["name"]))
	for id: String in s["payload"]:
		line.add_child(_amount(id, s["payload"][id]))
	var when := HudStyle.label("%s · %d RUN%s" % [LEG_TEXT[s["leg"]], s["runs_left"], "" if s["runs_left"] == 1 else "S"],
			HudStyle.SMALL, HudStyle.AMBER, "mono")
	when.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	line.add_child(when)
	row.add_child(line)
	var track := Control.new()
	track.custom_minimum_size = Vector2(0.0, 18.0)
	track.draw.connect(_draw_track.bind(track, s))
	row.add_child(track)
	return row


## MARS ---- EARTH; out goes right, processing waits at Earth, back comes left.
func _draw_track(track: Control, s: Dictionary) -> void:
	var f := HudStyle.font("caps", 12)
	var y := track.size.y * 0.5
	var from := 52.0
	var to := track.size.x - 60.0
	track.draw_string(f, Vector2(0.0, y + 4.0), "MARS", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, HudStyle.TEXT_DIM)
	track.draw_string(f, Vector2(to + 12.0, y + 4.0), "EARTH", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, HudStyle.TEXT_DIM)
	track.draw_dashed_line(Vector2(from, y), Vector2(to, y), HudStyle.SEGMENT_OFF, 1.0, 6.0)
	var trip := 1.0  # processing: at Earth
	if s["leg"] != "processing":
		var through := 1.0 - float(s["runs_left"]) / int(s["leg_runs"])
		trip = through if s["leg"] == "out" else 1.0 - through
	var at := Vector2(lerpf(from, to, trip), y)
	track.draw_circle(at, 9.0, Color(HudStyle.AMBER, 0.22))
	track.draw_circle(at, 4.5, HudStyle.AMBER)


func _offer(id: String, n: int) -> HBoxContainer:
	var recipe: Dictionary = Shipments.data()["recipes"][id]
	var cargo := Shipments.payload_for(id, n)
	var check := Shipments.can_send(cargo)
	var line := _box(HBoxContainer.new(), 14)
	line.add_child(_name_label(recipe["name"] + (" ×%d" % n if n > 1 else "")))
	for r: String in cargo:
		line.add_child(_amount(r, cargo[r]))
	line.add_child(_amount("propellant", int(Shipments.data()["propellant"])))
	var why := HudStyle.label(check["reason"], HudStyle.SMALL, HudStyle.TEXT_DIM)
	why.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	line.add_child(why)
	line.add_child(_launch_button(id, n))
	return line


func _launch_button(id: String, n: int) -> Button:
	var cargo := Shipments.payload_for(id, n)
	var button := Button.new()
	button.name = "launch_%s_%d" % [id, n]
	button.text = "LAUNCH" if n == 1 else "LAUNCH ×%d" % n
	button.disabled = not Shipments.can_send(cargo)["ok"]
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void:
		Shipments.send(cargo)
		refresh())
	return button


func _wrapped(text: String, color: Color) -> Label:
	var l := HudStyle.label(text, HudStyle.SMALL, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _name_label(text: String) -> Label:
	var l := HudStyle.label(text, HudStyle.SMALL + 2, HudStyle.TEXT, "medium")
	l.custom_minimum_size.x = 170.0
	return l


func _amount(resource: String, n: int) -> HBoxContainer:
	var pair := _box(HBoxContainer.new(), 5)
	pair.add_child(ResourceIcon.make(resource, ICON))
	pair.add_child(HudStyle.label(str(n), HudStyle.SMALL, HudStyle.TEXT, "mono"))
	return pair


func _box(box: BoxContainer, gap: int) -> BoxContainer:
	box.add_theme_constant_override("separation", gap)
	return box


## Stand-alone only: one canister on each leg and something left to send.
func _sample() -> void:
	SaveGame.new_game()
	GameState.buildings = {"return_launcher": 2}
	GameState.propellant = 12
	Economy.from_dict({"iron": 80, "ice": 20, "lumenite": 60, "vantrium": 16, "areite": 6, "solite": 2})
	StoryDirector.set_flag("unlocked_earth_missiles")
	StoryDirector.set_flag("shipment_sent")
	var backdrop := ColorRect.new()
	backdrop.color = Color("0a0f1a")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	move_child(backdrop, 0)
	for step: Array in [["earth_missiles", 1, 2], ["precision_optics", 1, 1], ["funding", 2, 1]]:
		Shipments.send(Shipments.payload_for(step[0], step[1]))
		for i: int in step[2]:
			Shipments.advance()
