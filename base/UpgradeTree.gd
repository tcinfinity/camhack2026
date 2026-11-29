extends Control
## The UPGRADES tab: every building tier, chassis and module as a graph, one
## column per building, lines for what needs what. Pointing at a node (or
## walking to it with the arrows) shows it on the right, with what is in the way
## or a button that buys it (Space / Enter). The graph scrolls and drags when it
## does not fit. BaseUI shows it and calls refresh(). Data: UpgradeGraph.

const Graph := preload("res://base/UpgradeGraph.gd")
const NodeButton := preload("res://base/UpgradeNode.gd")

const TOP := 112.0      # below the hub tabs
const BOTTOM := 84.0    # above Houston's line
const DETAIL_W := 300.0
const GAP := 12.0
const COL_W := 96.0
const SPINE_X := 34.0   # a column's tier tiles are centred here
const ITEM_X := 68.0    # and what branches off them here
const HEAD_H := 54.0
const PRICE_H := 22.0
const ITEM_H := 68.0
const ROW_GAP := 34.0

var selected := ""
var hovered := ""
var buy_button: Button
var _nodes := {}     # key -> UpgradeGraph node
var _widgets := {}   # key -> NodeButton
var _names := {}     # item key -> Label
var _heads := {}     # column -> Label
var _edges := []
var _canvas: Control
var _scroll: ScrollContainer
var _store: ResourceStrip
var _shards: Label
var _detail: VBoxContainer
var _cost: HBoxContainer
var _dragging := false


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_graph_panel()
	_build_detail_panel()


## Brings every node, line and panel in step with Buildings, Loadout and Economy.
func refresh() -> void:
	_nodes = Graph.nodes()
	_edges = Graph.edges()
	if _widgets.is_empty():
		_build_nodes()
		selected = GameState.arg_value("--upgrade-select", selected)  # captures
	if not _nodes.has(selected):
		selected = _first_choice()
	_store.show_stock(Economy.inventory())
	_shards.text = "Echo shards %d" % GameState.echo_shards
	_shards.visible = GameState.echo_shards > 0
	for key: String in _widgets:
		var node: Dictionary = _nodes[key]
		_widgets[key].show_node(node, key == selected)
		if _names.has(key):
			_names[key].text = node["title"]
			HudStyle.recolor(_names[key], HudStyle.TEXT if node["state"] in ["owned", "available"]
					else Color(HudStyle.TEXT, 0.45))
	for column: String in _heads:
		_heads[column].text = "Field kit" if column == "kit" else \
				("?" if Graph.hidden(column) else str(Buildings.info(column)["name"]))
	_canvas.queue_redraw()
	_fill_detail()


func select(key: String) -> void:
	if not _nodes.has(key):
		return
	selected = key
	hovered = ""
	refresh()
	if _scroll.is_inside_tree():
		_scroll.ensure_control_visible(_widgets[key])


## Buys the shown node, if it can be.
func buy() -> void:
	if Graph.buy(selected):
		Audio.sfx("upload")
		refresh()


## The nearest node from the selection in direction `by` (a unit axis vector).
func step(by: Vector2) -> void:
	if not _widgets.has(selected):
		return
	var from := _centre(selected)
	var best := ""
	var score := INF
	for key: String in _widgets:
		var off := _centre(key) - from
		var along := off.dot(by)
		var aside := absf(off.dot(by.orthogonal()))
		if along > 1.0 and along + aside * 2.0 < score:
			score = along + aside * 2.0
			best = key
	if best != "":
		Audio.sfx("click")
		select(best)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	for move: Array in [["ui_left", "move_left", Vector2.LEFT], ["ui_right", "move_right", Vector2.RIGHT],
			["ui_up", "move_up", Vector2.UP], ["ui_down", "move_down", Vector2.DOWN]]:
		if event.is_action_pressed(move[0]) or (InputMap.has_action(move[1]) and event.is_action_pressed(move[1])):
			step(move[2])
			get_viewport().set_input_as_handled()
			return
	if not event.is_echo() and (event.is_action_pressed("primary") or event.is_action_pressed("ui_accept")):
		buy()
		get_viewport().set_input_as_handled()


func _centre(key: String) -> Vector2:
	return _widgets[key].position + _widgets[key].size * 0.5


## What can be bought now, else what could be, else the first node.
func _first_choice() -> String:
	var next := ""
	for key: String in _nodes:
		if _nodes[key]["state"] == "available":
			if _nodes[key]["affordable"]:
				return key
			if next == "":
				next = key
	return next if next != "" else str(_nodes.keys()[0])


# --- building ---------------------------------------------------------------

func _build_graph_panel() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _glass(10.0))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = HudStyle.INSET
	panel.offset_top = TOP
	panel.offset_right = -(HudStyle.INSET + DETAIL_W + GAP)
	panel.offset_bottom = -BOTTOM
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	column.add_child(head)
	head.add_child(HudStyle.label("Upgrades", 22, HudStyle.TEXT, "bold"))
	_store = ResourceStrip.new(HudStyle.TEXT)
	_store.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_store)
	_shards = HudStyle.label("", 15, HudStyle.TEXT_DIM)
	head.add_child(_shards)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_canvas = Control.new()
	_canvas.size_flags_horizontal = Control.SIZE_SHRINK_CENTER | Control.SIZE_EXPAND
	_canvas.size_flags_vertical = Control.SIZE_SHRINK_CENTER | Control.SIZE_EXPAND
	_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	_canvas.draw.connect(_draw_canvas)
	_canvas.gui_input.connect(_drag)
	_scroll.add_child(_canvas)


func _drag(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		_scroll.scroll_horizontal -= int(event.relative.x)
		_scroll.scroll_vertical -= int(event.relative.y)


func _build_detail_panel() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _glass(18.0))
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.offset_left = -(HudStyle.INSET + DETAIL_W)
	panel.offset_right = -HudStyle.INSET
	panel.offset_top = -BOTTOM
	panel.offset_bottom = -BOTTOM
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN  # the top right stays clear
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 8)
	column.add_child(_detail)
	_cost = HBoxContainer.new()
	_cost.add_theme_constant_override("separation", 6)
	column.add_child(_cost)
	buy_button = Button.new()
	buy_button.focus_mode = Control.FOCUS_NONE
	buy_button.custom_minimum_size.y = 42.0
	buy_button.add_theme_font_override("font", HudStyle.font("caps_bold", 18))
	buy_button.add_theme_color_override("font_color", HudStyle.CYAN)
	buy_button.add_theme_color_override("font_disabled_color", Color(HudStyle.TEXT, 0.35))
	buy_button.add_theme_stylebox_override("normal", HudStyle.panel(HudStyle.CYAN, Color(HudStyle.CYAN, 0.12)))
	buy_button.add_theme_stylebox_override("hover", HudStyle.panel(HudStyle.CYAN, Color(HudStyle.CYAN, 0.28)))
	buy_button.add_theme_stylebox_override("disabled", HudStyle.panel())
	buy_button.pressed.connect(buy)
	column.add_child(buy_button)


func _glass(margin: float) -> StyleBoxFlat:
	var box := HudStyle.panel(HudStyle.BORDER, Color(0.02, 0.035, 0.065, 0.9), margin)
	box.set_corner_radius_all(6)
	return box


## Rows are as tall as the busiest column needs under that tier.
func _build_nodes() -> void:
	var under := [0, 0, 0, 0]  # most items under each level, over all columns
	var count := {}            # [column, level] -> items
	for key: String in _nodes:
		var node: Dictionary = _nodes[key]
		if node["kind"] == "item" and node["level"] > 0:
			var at := [node["column"], node["level"]]
			count[at] = int(count.get(at, 0)) + 1
			under[node["level"]] = maxi(under[node["level"]], count[at])
	var row_y := [HEAD_H]  # level 0 (the kit) starts at the top
	var y := HEAD_H
	for level in range(1, 4):
		row_y.append(y)
		y += NodeButton.TILE.y + PRICE_H + under[level] * ITEM_H + ROW_GAP

	var placed := {}
	for key: String in _nodes:
		var node: Dictionary = _nodes[key]
		var x := Graph.COLUMNS.find(node["column"]) * COL_W
		var widget := NodeButton.new(key, node["kind"])
		if node["kind"] == "building":
			widget.position = Vector2(x + SPINE_X - widget.size.x * 0.5, row_y[node["level"]])
		else:
			var at := [node["column"], node["level"]]
			var n := int(placed.get(at, 0))
			placed[at] = n + 1
			var level: int = node["level"]
			var top: float = HEAD_H if level == 0 else row_y[level] + NodeButton.TILE.y + PRICE_H
			var centre := x + (SPINE_X if level == 0 else ITEM_X)
			widget.position = Vector2(centre - widget.size.x * 0.5, top + n * ITEM_H)
			var title := HudStyle.label("", 13, HudStyle.TEXT, "cond_medium")
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			title.autowrap_mode = TextServer.AUTOWRAP_WORD
			title.add_theme_constant_override("line_spacing", -3)
			title.position = Vector2(centre - 30.0, widget.position.y + widget.size.y + 2.0)
			title.size = Vector2(60.0, 0.0)
			HudStyle.floating(title)
			title.label_settings.line_spacing = -4.0
			_names[key] = title
			_canvas.add_child(title)
		widget.pressed.connect(select.bind(key))
		widget.mouse_entered.connect(_hover.bind(key))
		widget.mouse_exited.connect(_hover.bind(""))
		_widgets[key] = widget
		_canvas.add_child(widget)
	for i in Graph.COLUMNS.size():
		var head := HudStyle.label("", 14, HudStyle.AMBER, "caps_bold")
		head.add_theme_font_override("font", HudStyle.font("cond_bold"))
		head.autowrap_mode = TextServer.AUTOWRAP_WORD
		head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_theme_constant_override("line_spacing", -3)
		head.position = Vector2(i * COL_W + SPINE_X - 40.0, 0.0)
		head.size = Vector2(80.0, HEAD_H - 16.0)
		_heads[Graph.COLUMNS[i]] = head
		_canvas.add_child(head)
	_canvas.custom_minimum_size = Vector2(Graph.COLUMNS.size() * COL_W + 8.0, y - ROW_GAP + 4.0)
	_build_legend(_canvas.custom_minimum_size.y)


## Under the field kit, where the graph is empty: in the header it pushed a
## late game's panel wide, under the goal card.
func _build_legend(bottom: float) -> void:
	var legend := VBoxContainer.new()
	legend.add_theme_constant_override("separation", 2)
	legend.position = Vector2(4.0, bottom - 66.0)
	for entry: Array in [["Built", HudStyle.GREEN], ["Available", HudStyle.CYAN], ["Locked", Color(HudStyle.TEXT, 0.4)]]:
		var swatch := HBoxContainer.new()
		swatch.add_theme_constant_override("separation", 6)
		var dot := ColorRect.new()
		dot.color = entry[1]
		dot.custom_minimum_size = Vector2(9, 9)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.add_child(dot)
		swatch.add_child(HudStyle.label(entry[0], 13, HudStyle.TEXT_DIM, "caps"))
		legend.add_child(swatch)
	_canvas.add_child(legend)


func _hover(key: String) -> void:
	hovered = key
	for k: String in _widgets:
		_widgets[k].queue_redraw()
	_canvas.queue_redraw()
	_fill_detail()


# --- lines --------------------------------------------------------------------

func _draw_canvas() -> void:
	for i in range(1, Graph.COLUMNS.size()):
		_canvas.draw_line(Vector2(i * COL_W - 14.0, 8.0), Vector2(i * COL_W - 14.0, _canvas.size.y - 8.0),
				Color(1, 1, 1, 0.04), 1.0)
	var focus := hovered if hovered != "" else selected
	var path := _chain(focus)
	for lit: bool in [false, true]:  # the focused chain on top
		for edge: Dictionary in _edges:
			var on: bool = edge["to"] in path and edge["from"] in path
			if on == lit and _widgets.has(edge["from"]) and _widgets.has(edge["to"]):
				_draw_edge(edge, on)


## `key` and everything it needs, all the way back.
func _chain(key: String) -> Array:
	var out := [key]
	var i := 0
	while i < out.size():
		for edge: Dictionary in _edges:
			if edge["to"] == out[i] and edge["from"] not in out:
				out.append(edge["from"])
		i += 1
	return out


func _draw_edge(edge: Dictionary, lit: bool) -> void:
	var a: Control = _widgets[edge["from"]]
	var b: Control = _widgets[edge["to"]]
	var met: bool = _nodes[edge["from"]]["state"] == "owned"
	var color := Color(HudStyle.GREEN, 0.75) if met else Color(HudStyle.TEXT, 0.22)
	if lit:
		color = HudStyle.GREEN if met else HudStyle.AMBER
	var width := 2.5 if lit else 1.5
	var from_mid := a.position + a.size * 0.5
	var to_mid := b.position + b.size * 0.5
	if not edge["cross"]:
		if _nodes[edge["to"]]["kind"] == "building":
			_canvas.draw_line(Vector2(from_mid.x, a.position.y + a.size.y), Vector2(to_mid.x, b.position.y), color, width, true)
		else:  # down the spine, then across to the disc
			_canvas.draw_polyline(PackedVector2Array([Vector2(from_mid.x, a.position.y + a.size.y),
					Vector2(from_mid.x, to_mid.y), Vector2(b.position.x, to_mid.y)]), color, width, true)
		return
	# a requirement from another column: a dashed curve between the facing sides
	var side := signf(to_mid.x - from_mid.x)
	var start := from_mid + Vector2(side * a.size.x * 0.5, 0.0)
	var end := to_mid - Vector2(side * b.size.x * 0.5, 0.0)
	if not lit:
		color = Color(color.lerp(HudStyle.AMBER, 0.0 if met else 0.8), 0.5)
	var bend := Vector2((end.x - start.x) * 0.5, 0.0)
	var points := PackedVector2Array()
	for i in 41:
		points.append(start.bezier_interpolate(start + bend, end - bend, end, i / 40.0))
	for i in range(0, 39, 3):
		_canvas.draw_line(points[i], points[i + 2], color, width, true)
	_canvas.draw_circle(end, 3.0, color, true, -1.0, true)


# --- the node shown on the right ----------------------------------------------

func _fill_detail() -> void:
	var key := hovered if hovered != "" else selected
	if not _nodes.has(key):
		return
	var node: Dictionary = _nodes[key]
	var state: String = node["state"]
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	for child in _cost.get_children():
		_cost.remove_child(child)
		child.queue_free()
	var kind := "Undiscovered"
	if state != "hidden":
		if node["kind"] == "item":
			kind = "Chassis" if node["table"] == "chassis" else "Module"
		else:
			kind = "Building · tier %d of %d" % [node["tier"], (Buildings.info(node["id"])["tiers"] as Array).size()]
	_line(kind, 13, HudStyle.AMBER, "caps_bold")
	_line(node["name"], 26, HudStyle.TEXT, "bold")
	if node["unlocks"] != "":
		_line(node["unlocks"], 16)
	if state != "hidden" and node["kind"] == "building":
		var opens := PackedStringArray()
		for other: Dictionary in _nodes.values():
			if other["kind"] == "item" and other["column"] == node["id"] and other["level"] == node["tier"] \
					and other["state"] != "hidden":
				opens.append(other["title"])
		if not opens.is_empty():
			_line("Opens: " + ", ".join(opens), 15, HudStyle.TEXT_DIM)
	match state:
		"owned":
			_line("Built" if node["kind"] == "building" else "Owned", 17, HudStyle.GREEN, "medium")
		"building":
			_line("Under construction", 17, HudStyle.AMBER, "medium")
		"available":
			var short := _shortfall(node["cost"])
			_line("Available now" if short == "" else short, 17,
					HudStyle.CYAN if short == "" else HudStyle.RED, "medium")
		_:
			for reason: String in node["reasons"]:
				_line(reason, 16, HudStyle.AMBER if state == "locked" else HudStyle.TEXT_DIM, "medium")
	if state in ["available", "locked"]:
		_fill_cost(node["cost"])
	_cost.visible = _cost.get_child_count() > 0
	# the button acts on the selection, so it hides while another node is hovered
	buy_button.visible = key == selected and state in ["available", "locked"]
	buy_button.disabled = state != "available" or not node["affordable"]
	var verb := "Buy"
	if node["kind"] == "building" and state != "hidden":
		verb = "Build" if node["tier"] == 1 else "Upgrade"
	buy_button.text = verb.to_upper()


func _fill_cost(cost: Dictionary) -> void:
	if cost.is_empty():
		_cost.add_child(HudStyle.label("Free", 20, HudStyle.GREEN, "medium"))
	for r: String in cost:
		var have := GameState.echo_shards if r == "echo_shards" else Economy.amount(r)
		_cost.add_child(HudStyle.label(str(int(cost[r])), 20,
				HudStyle.TEXT if have >= int(cost[r]) else HudStyle.RED, "mono_bold"))
		_cost.add_child(ResourceIcon.make("echo_shard" if r == "echo_shards" else r, 20))
		var gap := Control.new()
		gap.custom_minimum_size.x = 6.0
		_cost.add_child(gap)


## "Need 20 more iron, 3 more areite", or "".
static func _shortfall(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for r: String in cost:
		var have := GameState.echo_shards if r == "echo_shards" else Economy.amount(r)
		if int(cost[r]) > have:
			parts.append("%d more %s" % [int(cost[r]) - have,
					"echo shards" if r == "echo_shards" else str(Economy.NAMES[r]).to_lower()])
	return "" if parts.is_empty() else "Need " + ", ".join(parts)


func _line(content: String, px: int, color := HudStyle.TEXT, kind := "label") -> void:
	var l := HudStyle.label(content, px, color, kind)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = DETAIL_W - 36.0
	_detail.add_child(l)
