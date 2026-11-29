class_name Globe
extends Control
## The base hub (CB-001 §5.1, CB-002 §4): a rotating holographic Mars over a
## dark mission-control backdrop; a pin per site with name, danger, resource
## tier, state and explored %; "?" prospects with their survey progress; the
## resource panel; a briefing card offering a surface run or, where a deposit
## is known, a deep dig, then `launch(site_id, kind)`. Drag to rotate, scroll
## to zoom a little. Text uses the HUD style (read only). Owner: A.
## CB-003: the tab row opens BASE, UPGRADES and LOGISTICS over the globe;
## LOADOUT launches the open (or first open) site's surface run.
## CB-004: from chapter 3 (the first Echo) the globe page offers the chase.
## #232: from chapter 6 it offers The Silence's readiness list, and in the final
## chapter the volcanic site is on the globe; its list leads to `face_silence`.
##
## Run alone: tools/godot.sh --path . res://scenes/Globe.tscn
## Capture:   ... -- --capture=out/globe.png --capture-after=2 [--globe-select=deep_canyon]
##            [--globe-explored=deep_canyon] [--globe-deposit=deep_canyon] [--globe-prospect=ash_ridge]
##            [--globe-page=base|upgrades|logistics]

## kind: "run" (surface run) or "dig" (deep dig).
signal launch(site_id: String, kind: String)
## CB-004: the player goes after the Echo.
signal chase
## The player engages The Silence (or goes to fit out for it).
signal face_silence

const SHADER := preload("res://fx/hologram_globe.gdshader")
const BASE := "res://base/Base.tscn"
const SILENCE_BRIEFING := "res://bosses/silence/SilenceBriefing.tscn"
const SILENCE_SPOT := {"lat": -32.0, "lon": 22.0}  # the volcanic ground, apart from the sites
const SILENCE_PIN := "silence"
const LOGISTICS := "res://logistics/ShipmentsPanel.tscn"
const BG_TOP := Color("0a0f1a")
const BG_BOTTOM := Color("03050a")
const SPIN := 0.07            # idle rotation, rad/s
const DRAG_RAD_PER_PX := 0.006
const ZOOM_MIN := 4.2
const ZOOM_MAX := 5.8
const PIN_PICK_PX := 34.0
const RESOURCE_NAMES := Economy.NAMES
const LABEL_GAP := 14.0
const STATE_TEXT := {"locked": "LOCKED", "available": "AVAILABLE", "explored": "EXPLORED", "depleted": "DEPLETED"}

var sites: Array[Dictionary] = []
var selected := ""             # site id whose briefing is open
var page := "globe"            # "globe" | "base" | "upgrades" | "logistics"
var tabs: HubTabs
var _page: Control             # what covers the globe on other pages
var _base: Control             # the base, built once and kept out of the tree when not shown
var _base_scene: PackedScene   # loaded with the hub, so opening BASE does not wait for it
var _resources: ResourceStrip
var hovered := ""
var briefing: Control          # The Silence's readiness list while open
var _silence_pin: MeshInstance3D
var _view: SubViewport
var _screen: TextureRect
var _cam: Camera3D
var _pivot: Node3D
var _mat: ShaderMaterial
var _pins := {}                # id -> Node3D (the pin head)
var _overlay: Control
var _brief: VBoxContainer
var _yaw := 0.0
var _pitch := 0.0
var _zoom := 4.9
var _dragging := false
var _drag_moved := 0.0
var _turn: Tween
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sites = SiteCatalog.all()
	if GameState.has_arg("--globe-chapter"):  # captures: the chase on offer
		GameState.chapter = int(GameState.arg_value("--globe-chapter"))
	_build_backdrop()
	_build_world()
	_build_overlay()
	_build_briefing()
	_build_silence_pin()
	if not GameState.demo_mode:  # so BASE opens without a stall
		BaseTerrain.warm()
		_base_scene = load(BASE)
	tabs = HubTabs.new()
	tabs.pressed.connect(show_page)
	add_child(tabs)
	add_child(preload("res://base/GoalCard.gd").new())  # top right on every hub page
	SiteRegistry.check_unlocks()
	GameState.site_changed.connect(func(_id: String) -> void: _refresh_states())
	_refresh_states()
	Economy.changed.connect(_refresh_resources)
	SiteRegistry.prospect_detected.connect(func(_id: String) -> void: _refresh_states())
	SiteRegistry.progress_changed.connect(func(_id: String) -> void: _refresh_states())
	_refresh_resources()
	_face(_first_open_site(), 0.0)
	resized.connect(_fit)
	_fit()
	var explored := GameState.arg_value("--globe-explored")  # captures: show the glow
	if explored != "":
		GameState.set_site_state(explored, "explored")
		GameState.set_site_explored(explored, 0.7)
	var deposit := GameState.arg_value("--globe-deposit")  # captures: hub states
	if deposit != "":
		GameState.story["deposits"] = [deposit]
		Economy.earn({"iron": 42, "ice": 17, "lumenite": 6, "vantrium": 1})
	var prospect := GameState.arg_value("--globe-prospect")
	if prospect != "":
		SiteRegistry.from_dict({prospect: {"found": true, "progress_m": 2000.0, "target_m": 5000.0}})
		_refresh_states()
	var pre := GameState.arg_value("--globe-select")
	if pre != "":
		select(pre)
	var start := GameState.arg_value("--globe-page")
	if start != "":
		show_page(start)


func _exit_tree() -> void:
	BaseTerrain.settle()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_base) and _base.get_parent() == null:
		_base.free()


## What covers the globe, or null on the globe page.
func page_node() -> Control:
	return _page


## A tab: "loadout" leaves for the loadout screen, the rest change the page.
func show_page(which: String) -> void:
	if which == "loadout":
		show_page("globe")
		proceed()
		return
	if which == page:
		return
	close_silence()
	var from_base := page in ["base", "upgrades"]
	page = which
	tabs.show_active(page)
	close_briefing()
	_overlay.visible = page == "globe"
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if page == "globe" else SubViewport.UPDATE_DISABLED
	if _page != null and not (from_base and page in ["base", "upgrades"]):
		remove_child(_page)
		if _page != _base:
			_page.queue_free()
		_page = null
	if page == "globe":
		_refresh_states()
		_refresh_resources()
		return
	if _page == null:
		_open_page()
	if page != "logistics":
		_page.show_tab(page)


func _open_page() -> void:
	if page == "logistics":
		_page = LoadoutScreen.backdrop()
		_page.mouse_filter = Control.MOUSE_FILTER_STOP
		var panel: Control = (load(LOGISTICS) as PackedScene).instantiate()
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		_page.add_child(panel)
		if LogisticsTutorial.wanted():
			_page.add_child(LogisticsTutorial.new(panel))
	else:
		if _base == null:
			if _base_scene == null:
				_base_scene = load(BASE)
			_base = _base_scene.instantiate()
		_page = _base
	add_child(_page)
	if page != "logistics":
		_page.ui.tabs.visible = false
	move_child(tabs, -1)


## Opens the briefing for an available or explored site and turns it to face
## the camera. Returns false for locked or depleted sites.
func select(site_id: String) -> bool:
	if _state(site_id) not in ["available", "explored"] or not _site(site_id).get("playable", true):
		return false
	selected = site_id
	_face(site_id, 0.6)
	_fill_briefing(_site(site_id))
	_brief.visible = true
	Audio.sfx("click")
	return true


## LAUNCH on the briefing card: a surface run, or a deep dig where known.
func confirm(kind := "run") -> void:
	if selected == "" or (kind == "dig" and not has_deposit(selected)):
		return
	Audio.sfx("upload")
	launch.emit(selected, kind)


## A deep deposit found at this site (by runs or surveys), kept in the save as
## GameState.story["deposits"].
static func has_deposit(site_id: String) -> bool:
	return site_id in (GameState.story.get("deposits", []) as Array)


## True once a run has found this locked site but it is not yet surveyed.
func _is_prospect(site_id: String) -> bool:
	return _state(site_id) == "locked" and SiteRegistry.is_found(site_id)


## F1 (Main.skip): launch the open briefing, or the first open site.
func proceed(kind := "run") -> void:
	if selected == "" and not select(_first_open_site()):
		return
	confirm(kind)


func close_briefing() -> void:
	selected = ""
	_brief.visible = false


## The final fight's site is up: the final chapter, the fight not yet won.
static func silence_on_globe() -> bool:
	return _silence_listed() and GameState.chapter >= 7


## The readiness list can be read: from the chapter that asks for it (CB-003 §6.1).
static func _silence_listed() -> bool:
	return not GameState.demo_mode and GameState.chapter >= 6 and not StoryDirector.flag("silence_defeated")


## The readiness list over the hub.
func open_silence() -> void:
	if briefing != null or not _silence_listed():
		return
	close_briefing()
	briefing = (load(SILENCE_BRIEFING) as PackedScene).instantiate()
	briefing.site_open = silence_on_globe()
	briefing.engage.connect(face_silence.emit)
	briefing.back.connect(close_silence)
	add_child(briefing)
	Audio.sfx("click")


func close_silence() -> void:
	if briefing != null:
		briefing.queue_free()
		briefing = null


## Screen position of a site's pin (overlay coordinates) and whether it faces us.
func pin_screen(site_id: String) -> Dictionary:
	var head: Node3D = _silence_pin if site_id == SILENCE_PIN else _pins.get(site_id)
	if head == null or _cam == null:
		return {"pos": Vector2.ZERO, "front": false}
	var p := head.global_position
	var normal := (p - _pivot.global_position).normalized()
	var front := normal.dot((_cam.global_position - p).normalized()) > -0.3  # limb pins count
	var scale := size / Vector2(_view.size) if _view.size.x > 0 else Vector2.ONE
	return {"pos": _cam.unproject_position(p) * scale, "front": front}


func _process(delta: float) -> void:
	_t += delta
	if not _dragging and selected == "" and (_turn == null or not _turn.is_running()):
		_yaw += SPIN * delta
	_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	_cam.position = Vector3(0.0, 0.0, _zoom)
	for id: String in _pins:
		var head: Node3D = _pins[id]
		if _state(id) == "available":
			head.scale = Vector3.ONE * (1.0 + 0.15 * sin(_t * 4.0))
	if _silence_pin != null:
		_silence_pin.scale = Vector3.ONE * (1.4 + 0.4 * sin(_t * 3.0))
	_overlay.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_moved = 0.0
			else:
				_dragging = false
				if _drag_moved < 6.0:
					_click(mb.position)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom - 0.1, ZOOM_MIN, ZOOM_MAX)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom + 0.1, ZOOM_MIN, ZOOM_MAX)
		return
	var mm := event as InputEventMouseMotion
	if mm != null:
		if _dragging:
			_drag_moved += mm.relative.length()
			_yaw += mm.relative.x * DRAG_RAD_PER_PX
			_pitch = clampf(_pitch + mm.relative.y * DRAG_RAD_PER_PX, -1.1, 1.1)
		hovered = _pin_at(mm.position)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hovered != "" else Control.CURSOR_ARROW


func _unhandled_input(event: InputEvent) -> void:
	if page != "globe":
		return
	if briefing != null:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			close_silence()
		return
	if selected != "" and (event.is_action_pressed("primary") or event.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		confirm()
	elif selected != "" and event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).physical_keycode == KEY_G:
		get_viewport().set_input_as_handled()
		confirm("dig")
	elif selected != "" and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_briefing()


func _click(at: Vector2) -> void:
	var id := _pin_at(at)
	if id == SILENCE_PIN:
		open_silence()
	elif id != "":
		select(id)


func _pin_at(at: Vector2) -> String:
	var best := ""
	var best_d := PIN_PICK_PX
	for s in sites:
		var ps := pin_screen(s["id"])
		if not ps["front"]:
			continue
		var d: float = (ps["pos"] as Vector2).distance_to(at)
		if d < best_d:
			best_d = d
			best = s["id"]
	if _silence_pin != null:
		var ps := pin_screen(SILENCE_PIN)
		if ps["front"] and (ps["pos"] as Vector2).distance_to(at) < best_d:
			best = SILENCE_PIN
	return best


## Turns the globe so a site faces the camera.
func _face(site_id: String, seconds: float) -> void:
	var d := SiteCatalog.direction(_site(site_id))
	var yaw := -atan2(d.x, d.z)
	var pitch := asin(clampf(d.y, -1.0, 1.0))
	yaw = _yaw + wrapf(yaw - _yaw, -PI, PI)
	if seconds <= 0.0:
		_yaw = yaw
		_pitch = pitch
		return
	if _turn != null:
		_turn.kill()
	_turn = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_turn.tween_property(self, "_yaw", yaw, seconds)
	_turn.tween_property(self, "_pitch", pitch, seconds)


func _site(id: String) -> Dictionary:
	for s in sites:
		if s["id"] == id:
			return s
	return {}


func _state(id: String) -> String:
	return GameState.site_state(id)


func _first_open_site() -> String:
	for s in sites:
		if _state(s["id"]) in ["available", "explored"]:
			return s["id"]
	return sites[0]["id"]


func _state_color(state: String) -> Color:
	match state:
		"available":
			return HudStyle.CYAN
		"explored":
			return HudStyle.AMBER
		"depleted":
			return Color(HudStyle.TEXT_DIM, 0.45)
	return Color(HudStyle.TEXT_DIM, 0.6)


# --- building -------------------------------------------------------------------

func _build_backdrop() -> void:
	var bg := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, BG_TOP)
	grad.set_color(1, BG_BOTTOM)
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	bg.texture = tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var grid := Control.new()
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.draw.connect(func() -> void:
		var c := Color(HudStyle.CYAN, 0.045)
		var step := 48.0
		var x := fmod(grid.size.x * 0.5, step)
		while x < grid.size.x:
			grid.draw_line(Vector2(x, 0.0), Vector2(x, grid.size.y), c, 1.0)
			x += step
		var y := fmod(grid.size.y * 0.5, step)
		while y < grid.size.y:
			grid.draw_line(Vector2(0.0, y), Vector2(grid.size.x, y), c, 1.0)
			y += step)
	add_child(grid)


func _build_world() -> void:
	_view = SubViewport.new()
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_screen = TextureRect.new()
	_screen.texture = _view.get_texture()
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)

	var root := Node3D.new()
	_view.add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.glow_enabled = true
	env.environment.glow_intensity = 0.5
	env.environment.glow_bloom = 0.04
	env.environment.glow_hdr_threshold = 0.8
	root.add_child(env)
	_cam = Camera3D.new()
	_cam.fov = 34.0
	_cam.position = Vector3(0.0, 0.0, _zoom)
	root.add_child(_cam)
	_cam.current = true

	_pivot = Node3D.new()
	root.add_child(_pivot)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 96
	sphere.rings = 48
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	var globe := MeshInstance3D.new()
	globe.mesh = sphere
	globe.material_override = _mat
	_pivot.add_child(globe)

	var stalk := CylinderMesh.new()
	stalk.top_radius = 0.004
	stalk.bottom_radius = 0.004
	stalk.height = 0.14
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.014
	head_mesh.height = 0.028
	for s in sites:
		var dir := SiteCatalog.direction(s)
		var base := Node3D.new()
		_pivot.add_child(base)
		base.position = dir
		base.look_at_from_position(dir, dir * 2.0, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var st := MeshInstance3D.new()
		st.mesh = stalk
		st.material_override = mat
		st.rotation_degrees.x = 90.0
		st.position = Vector3(0.0, 0.0, -0.07)
		base.add_child(st)
		var head := MeshInstance3D.new()
		head.mesh = head_mesh
		head.material_override = mat
		head.position = Vector3(0.0, 0.0, -0.14)
		base.add_child(head)
		_pins[s["id"]] = head


## The volcanic site: a red pin of its own, not one of the mining sites.
func _build_silence_pin() -> void:
	if not silence_on_globe():
		return
	var dir := SiteCatalog.direction(SILENCE_SPOT)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = HudStyle.RED * 1.8
	var mesh := SphereMesh.new()
	mesh.radius = 0.02
	mesh.height = 0.04
	_silence_pin = MeshInstance3D.new()
	_silence_pin.mesh = mesh
	_silence_pin.material_override = mat
	_silence_pin.position = dir * 1.06
	_pivot.add_child(_silence_pin)


func _build_overlay() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	var title := VBoxContainer.new()
	title.position = Vector2(HudStyle.INSET, 112.0)  # below the tabs
	title.add_theme_constant_override("separation", 2)
	title.add_child(HudStyle.text("Mars · Base", 13, HudStyle.AMBER, "caps"))
	title.add_child(HudStyle.text("Choose a site", 30, HudStyle.TEXT, "bold"))
	if GameState.demo_mode:  # CB-003 §7.2; normal play has the goal card instead
		title.add_child(preload("res://story/NextGoal.tscn").instantiate())
	if _chase_open():
		var hunt := _text_button("The Echo is out there · go after it", HudStyle.RED, chase.emit)
		hunt.name = "Chase"
		hunt.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		title.add_child(hunt)
	if _silence_listed():
		var final := _text_button("The Silence is waiting · face it" if silence_on_globe()
				else "The Silence · readiness list", HudStyle.RED, open_silence)
		final.name = "Silence"
		final.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		title.add_child(final)
	var gap := Control.new()
	gap.custom_minimum_size.y = 14.0
	title.add_child(gap)
	title.add_child(HudStyle.text("In store", 11, HudStyle.TEXT_DIM, "caps"))
	_resources = ResourceStrip.new()
	_resources.columns = 3
	title.add_child(_resources)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(title)
	var hint := HudStyle.text("Drag to rotate · scroll to zoom · click a site", 12, HudStyle.TEXT_DIM, "caps")
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(HudStyle.INSET, -HudStyle.INSET)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_overlay.add_child(hint)


## Chapter 3 has started and the Echo is still at large. Not in --demo.
static func _chase_open() -> bool:
	return not GameState.demo_mode and GameState.chapter >= 3 and not StoryDirector.flag("chase_won")


func _build_briefing() -> void:
	_brief = VBoxContainer.new()
	_brief.add_theme_constant_override("separation", 8)
	_brief.custom_minimum_size.x = 380.0
	_brief.visible = false
	add_child(_brief)


func _fit() -> void:
	_view.size = Vector2i(size.round()) if size.x > 0.0 else Vector2i(1600, 900)
	_brief.position = Vector2(size.x - HudStyle.INSET - 380.0, size.y * 0.28)


func _refresh_resources() -> void:
	_resources.show_stock(Economy.inventory())


func _refresh_states() -> void:
	var dirs: Array[Vector4] = []
	var glow: Array[float] = []
	var dim: Array[float] = []
	for s in sites:
		var id: String = s["id"]
		var st := _state(id)
		var d := SiteCatalog.direction(s)
		dirs.append(Vector4(d.x, d.y, d.z, 0.0))
		glow.append(maxf(GameState.site_explored(id), 0.6) if st == "explored" else GameState.site_explored(id))
		dim.append(1.0 if st in ["locked", "depleted"] and not _is_prospect(id) else 0.0)
		var head: MeshInstance3D = _pins[id]
		var col := HudStyle.AMBER if _is_prospect(id) else _state_color(st)
		(head.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b) * (1.6 if st != "locked" or _is_prospect(id) else 0.7)
		head.scale = Vector3.ONE
	_mat.set_shader_parameter("site_dir", dirs)
	_mat.set_shader_parameter("site_glow", glow)
	_mat.set_shader_parameter("site_dim", dim)


func _fill_briefing(s: Dictionary) -> void:
	for c in _brief.get_children():
		c.queue_free()
	var add := func(n: Control) -> void: _brief.add_child(n)
	add.call(HudStyle.text("Briefing · danger %d / 5" % s["danger"], 12, HudStyle.AMBER, "caps"))
	add.call(HudStyle.text(s["name"], 34, HudStyle.TEXT, "bold"))
	var rows := [
		["Known hazards", ", ".join(s.get("hazards", []))],
		["Camera", "Mk %s or better" % ["I", "II", "III", "IV"][clampi(int(s.get("camera_tier", 1)), 1, 4) - 1]],
		["Upgrades", ", ".join(s.get("upgrades", [])) if not (s.get("upgrades", []) as Array).is_empty() else "none needed"],
	]
	if _state(s["id"]) == "explored":
		rows.append(["Explored", "%d%%" % roundi(GameState.site_explored(s["id"]) * 100.0)])
	add.call(_minerals_row("Surface run scoops", s["surface"]))
	add.call(_minerals_row("Deep dig mines · tier %s" % ["I", "II", "III"][int(s["resource_tier"]) - 1], s["dig"]))
	for r: Array in rows:
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		row.add_child(HudStyle.text(r[0], 11, HudStyle.TEXT_DIM, "caps"))
		var v := HudStyle.text(r[1], 17, HudStyle.TEXT, "label")
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.custom_minimum_size.x = 380.0
		row.add_child(v)
		add.call(row)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 28)
	buttons.add_child(_text_button("Surface run · space", HudStyle.CYAN, confirm.bind("run")))
	if has_deposit(s["id"]):
		buttons.add_child(_text_button("Deep dig · G", HudStyle.AMBER, confirm.bind("dig")))
	buttons.add_child(_text_button("Back · esc", HudStyle.TEXT_DIM, close_briefing))
	var gap := Control.new()
	gap.custom_minimum_size.y = 10.0
	add.call(gap)
	if not has_deposit(s["id"]):
		add.call(HudStyle.text("Deep dig: no deposit found here yet", 12, HudStyle.TEXT_DIM, "caps"))
	add.call(buttons)


## An icon and name for each resource a site's run or dig gives.
func _minerals_row(title: String, resources: Array) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.add_child(HudStyle.text(title, 11, HudStyle.TEXT_DIM, "caps"))
	var line := HFlowContainer.new()
	line.custom_minimum_size.x = 380.0
	line.add_theme_constant_override("h_separation", 16)
	for r: String in resources:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 6)
		pair.add_child(ResourceIcon.make(r, 18))
		pair.add_child(HudStyle.text(RESOURCE_NAMES[r], 17, ResourceIcon.color(r), "label"))
		line.add_child(pair)
	row.add_child(line)
	return row


## A boxless text button: spaced caps with a thin underline.
func _text_button(text: String, color: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", HudStyle.font("caps_bold", 14))
	b.add_theme_font_size_override("font_size", 14)
	for st: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(st, color if st == "font_color" else color.lightened(0.25))
	for sb: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(sb, StyleBoxEmpty.new())
	b.draw.connect(func() -> void: b.draw_line(Vector2(0, b.size.y - 2), Vector2(b.size.x, b.size.y - 2), Color(color, 0.8), 1.0))
	b.pressed.connect(action)
	return b


## Where each visible pin's label goes: {id: {"at": baseline of the name,
## "rect": the label's box, "corner": where the leader meets it}}. Labels sit
## outward, away from the globe's centre (so limb labels hang in the dark
## space beside it), and each takes the first of its four corners that stays
## on screen and keeps LABEL_GAP from labels placed before it and from other
## pins, so sites close together (Ash Ridge, Plains of Dust) don't crowd.
func _label_layout() -> Dictionary:
	var f_name := HudStyle.font("caps_bold", 15)
	var f_small := HudStyle.font("caps", 11)
	var pins := {}
	for s in sites:
		var ps := pin_screen(s["id"])
		if ps["front"]:
			pins[s["id"]] = ps["pos"]
	var order: Array = pins.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return pins[a].y < pins[b].y)
	var bounds := Rect2(Vector2.ZERO, _overlay.size).grow(-8.0)
	if _brief.visible:
		bounds.end.x = minf(bounds.end.x, _brief.position.x - 16.0)
	var placed: Array[Rect2] = []
	var out := {}
	var centre := _cam.unproject_position(_pivot.global_position) * (_overlay.size / Vector2(_view.size))
	for id: String in order:
		var s := _site(id)
		var p: Vector2 = pins[id]
		var tier_txt := "RES %s" % ["I", "II", "III"][int(s["resource_tier"]) - 1]
		var w := maxf(f_name.get_string_size(_pin_name(s), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x,
				62.0 + f_small.get_string_size(tier_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x) + 4.0
		var size := Vector2(w, 52.0)
		var choice := {}
		var out_dir := (p - centre).normalized() if p.distance_to(centre) > 1.0 else Vector2(1.0, -1.0)
		var cands: Array = [["ur", Vector2(26.0, -34.0), Vector2(1, -1)], ["dr", Vector2(26.0, 30.0), Vector2(1, 1)],
				["ul", Vector2(-26.0 - w, -34.0), Vector2(-1, -1)], ["dl", Vector2(-26.0 - w, 30.0), Vector2(-1, 1)]]
		cands.sort_custom(func(x: Array, y: Array) -> bool:
			return (x[2] as Vector2).normalized().dot(out_dir) > (y[2] as Vector2).normalized().dot(out_dir))
		for c: Array in cands:
			var at: Vector2 = p + c[1]
			var rect := Rect2(at + Vector2(-2.0, -15.0), size)
			var ok := bounds.encloses(rect)
			for r in placed:
				ok = ok and not r.grow(LABEL_GAP).intersects(rect)
			for other: String in pins:
				ok = ok and (other == id or not rect.grow(6.0).has_point(pins[other]))
			var corner := Vector2(rect.position.x if c[0][1] == "r" else rect.end.x,
					rect.end.y - 10.0 if c[0][0] == "u" else rect.position.y + 4.0)
			if ok or choice.is_empty():  # fall back to up-right if nothing fits
				choice = {"at": at, "rect": rect, "corner": corner}
			if ok:
				break
		placed.append(choice["rect"])
		out[id] = choice
	return out


func _draw_overlay() -> void:
	var o := _overlay
	_draw_silence()
	var layout := _label_layout()
	for s in sites:
		var id: String = s["id"]
		var ps := pin_screen(id)
		if not ps["front"]:
			continue
		var st := _state(id)
		var prospect := _is_prospect(id)
		var col := HudStyle.AMBER if prospect else _state_color(st)
		var a: float = 1.0 if (id == hovered or id == selected) else 0.85
		var p: Vector2 = ps["pos"]
		# Leader from the pin to its label (placed clear of the others).
		var lay: Dictionary = layout.get(id, {})
		if lay.is_empty():
			continue
		var at: Vector2 = lay["at"]
		var corner: Vector2 = lay["corner"]
		HudStyle.draw_rule(o, p + (corner - p).normalized() * 5.0, corner, Color(col, 0.7 * a))
		var f_name := HudStyle.font("caps_bold", 15)
		var f_small := HudStyle.font("caps", 11)
		HudStyle.draw_text(o, f_name, at, _pin_name(s), 15, Color(col, a))
		if prospect:
			_draw_survey(at, id, a)
			continue
		# Danger pips: 5 small diamonds, filled up to the level.
		for i in 5:
			var c := at + Vector2(5.0 + i * 11.0, 12.0)
			var on: bool = i < int(s["danger"])
			var pts := PackedVector2Array([c + Vector2(0, -4), c + Vector2(4, 0), c + Vector2(0, 4), c + Vector2(-4, 0)])
			if on:
				o.draw_colored_polygon(pts, Color(HudStyle.RED if s["danger"] >= 4 else HudStyle.AMBER, a))
			else:
				pts.append(pts[0])
				o.draw_polyline(pts, Color(HudStyle.TEXT_DIM, 0.5 * a), 1.0, true)
		var tier_txt := "RES %s" % ["I", "II", "III"][int(s["resource_tier"]) - 1]
		HudStyle.draw_text(o, f_small, at + Vector2(62.0, 16.0), tier_txt, 11, Color(HudStyle.TEXT_DIM, a))
		var state_text: String = STATE_TEXT.get(st, st.to_upper())
		var explored := GameState.site_explored(id)
		if explored > 0.0 and st != "locked":
			state_text += " · %d%%" % roundi(explored * 100.0)
		HudStyle.draw_text(o, f_small, at + Vector2(0.0, 32.0), state_text, 11, Color(col, a))
		if id == hovered and st == "locked" and str(s.get("unlock", "")) != "":
			HudStyle.draw_text(o, HudStyle.font("label"), at + Vector2(0.0, 50.0), "  ·  ".join([str(s["unlock"]),
					SiteRegistry.requirement_progress(id)]).trim_suffix("  ·  "), 14, HudStyle.TEXT)


func _draw_silence() -> void:
	if _silence_pin == null:
		return
	var ps := pin_screen(SILENCE_PIN)
	if not ps["front"]:
		return
	var at: Vector2 = ps["pos"] + Vector2(18.0, 4.0)
	HudStyle.draw_text(_overlay, HudStyle.font("caps_bold", 15), at, "THE SILENCE", 15, HudStyle.RED)
	HudStyle.draw_text(_overlay, HudStyle.font("caps", 11), at + Vector2(0.0, 16.0),
			"VOLCANIC · EXTREME", 11, HudStyle.AMBER)


## A found but unsurveyed site is only a "?" until it unlocks.
func _pin_name(s: Dictionary) -> String:
	return "? Prospect" if _is_prospect(s["id"]) else str(s["name"])


## "SURVEY 40%" with a thin progress line under the "?".
func _draw_survey(at: Vector2, site_id: String, a: float) -> void:
	var k := SiteRegistry.unlock_progress(site_id)
	var f := HudStyle.font("caps", 11)
	HudStyle.draw_text(_overlay, f, at + Vector2(0.0, 16.0), "SURVEY %d%%" % roundi(k * 100.0), 11, Color(HudStyle.AMBER, a))
	_overlay.draw_line(at + Vector2(0.0, 24.0), at + Vector2(90.0, 24.0), Color(HudStyle.TEXT, 0.15), 2.0)
	_overlay.draw_line(at + Vector2(0.0, 24.0), at + Vector2(90.0 * k, 24.0), Color(HudStyle.AMBER, a), 2.0)
