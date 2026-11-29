class_name Splash
extends Control
## The first screen (CB-002 §1.1): a slow pan over Earth at night behind the
## title, with New Game, Load, Settings and Quit. Emits new_game / continue_game
## after preparing SaveGame state; Main decides where to go. Under --autoplay it
## presses New Game by itself. Load lists the autosave (the slot saved last) and
## every slot, each of which can be deleted. Once anything is saved New Game asks
## which slot to use (not in --demo or --autoplay), and asks again before using
## one that holds a game. The note under Load says if a save is damaged. Owner: A.
##
## Run alone: tools/godot.sh --path . res://scenes/Splash.tscn

signal new_game
signal continue_game

const SHADER := preload("res://fx/earth_night.gdshader")
const MONTHS: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const CLOUDS := preload("res://fx/earth_clouds.gdshader")
const AIR := preload("res://fx/earth_atmosphere.gdshader")
## NASA Blue Marble (day) and Black Marble (city lights, with a water mask).
const DAY_MAP := preload("res://art/earth/earth_day.jpg")
const LIGHTS_WATER := preload("res://art/earth/earth_lights_water.png")
const CLOUD_RADIUS := 1.006
const AIR_RADIUS := 1.03

var _view: SubViewport
var _cam: Camera3D
var _earth: MeshInstance3D
var _clouds: MeshInstance3D
var _air: MeshInstance3D
var _menu: VBoxContainer
var _settings: VBoxContainer
var _list: VBoxContainer
var _confirm: VBoxContainer
var _ask: Label
var _note: Label
var _buttons := {}  # id -> Button
var _mode := ""  # the slot list up: "load" | "new" | "" (none)
var _details := {}  # row id -> what the row says
var _on_yes := Callable()  # what the confirm's second button does
var _asked_from := ""  # the button to go back to when it is not pressed
var _t := 0.0
var _chosen := false
var _volume: HSlider


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_space()
	_build_menu()
	resized.connect(_fit)
	_fit()
	Audio.music("menu")
	Audio.voice(StoryText.text("titles", "tagline"), "narrator", "title:tagline")
	# A returning player lands on Load; a presenter (--demo) always on New Game,
	# so one SPACE starts the demo even after a rehearsal left a save.
	var focus := "load" if not _buttons["load"].disabled and not GameState.demo_mode else "new"
	_buttons[focus].grab_focus.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	_earth.rotation.y = -0.75 + _t * 0.018  # Europe and Africa by night, dawn over Asia
	_cam.position = Vector3(sin(_t * 0.03) * 0.12, 0.55 + sin(_t * 0.05) * 0.03, 2.75)
	_cam.look_at(Vector3(-0.25, 0.62, 0.0))
	if not _chosen and GameState.has_arg("--autoplay") and _t >= Tuning.SPLASH_AUTO_S:
		start_new_game()


## New Game: a fresh save state in `slot`, then on to the launch pad. With no
## slot named: the first empty one, or the current one if all are used or nobody
## is there to choose (--demo, --autoplay).
func start_new_game(slot := 0) -> void:
	if _chosen:
		return
	_chosen = true
	Audio.sfx("click")
	if slot == 0 and not _unattended():
		slot = SaveGame.first_empty_slot()
	if slot != 0:
		SaveGame.current_slot = slot
	SaveGame.new_game()
	new_game.emit()
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://missions/launch/Launch.tscn")


func _unattended() -> bool:
	return GameState.demo_mode or GameState.has_arg("--autoplay")


## The menu's New Game: with something saved, the player picks the slot.
func ask_new_game() -> void:
	if _unattended() or range(1, SaveGame.SLOTS + 1).all(func(n: int) -> bool: return not SaveGame.has_slot(n)):
		start_new_game()
	else:
		show_list("new")


func asking() -> bool:
	return _confirm.visible


## "load" | "new" | "": the slot list that is up.
func listing() -> String:
	return _mode


## What the list says beside "auto" or "slot_N".
func row_text(id: String) -> String:
	return (_details[id] as Label).text


## The line under Load.
func note() -> String:
	return _note.text


## Load: restore `slot` (0: the one saved last), then on to the hub.
func start_load(slot := 0) -> bool:
	if slot == 0:
		slot = SaveGame.latest_slot()
	if _chosen or slot == 0 or not SaveGame.load_slot(slot):
		return false
	_chosen = true
	Audio.sfx("click")
	continue_game.emit()
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://scenes/Globe.tscn")
	return true


## The slots to load from or start in; "" goes back to the menu. `focus` is the
## button to land on, else the first that does something.
func show_list(mode: String, focus := "") -> void:
	var from := _mode
	_mode = mode
	_confirm.visible = false
	_menu.visible = mode == ""
	_list.visible = mode != ""
	_build_list()
	if mode == "":
		_refresh_note()
		if focus == "":
			focus = "load" if from == "load" and not _buttons["load"].disabled else "new"
	elif focus == "":
		var empty := SaveGame.first_empty_slot()
		focus = "auto" if mode == "load" else "slot_%d" % (empty if empty > 0 else SaveGame.AUTO_SLOT)
	_focus(focus)


## Deferred, and by id: the list may be rebuilt before the frame ends.
func _focus(id: String) -> void:
	_grab.call_deferred(id)


func _grab(id: String) -> void:
	if _buttons.has(id) and (_buttons[id] as Button).is_inside_tree():
		(_buttons[id] as Button).grab_focus()


func _build_list() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for id: String in _buttons.keys():
		if id == "auto" or id == "back" or id.begins_with("slot_") or id.begins_with("delete_"):
			_buttons.erase(id)
	_details = {}
	if _mode == "":
		return
	_list.add_child(HudStyle.text(StoryText.text("titles", _mode + "_list"), 15, HudStyle.CYAN, "caps"))
	if _mode == "load":
		var latest := SaveGame.latest_slot()
		_add_row("auto", "Autosave", "slot %d · %s" % [latest, _summary(latest)] if latest > 0
				else StoryText.text("titles", "slot_empty"), latest == 0, start_load.bind(latest))
	for slot in range(1, SaveGame.SLOTS + 1):
		var used := SaveGame.has_slot(slot)
		var pick: Callable
		if _mode == "load":
			pick = start_load.bind(slot)
		elif used:
			pick = _ask_first.bind("slot_%d" % slot, StoryText.text("titles", "new_game_ask") % slot,
					"new_game_keep", "new_game_replace", start_new_game.bind(slot))
		else:
			pick = start_new_game.bind(slot)
		var row := _add_row("slot_%d" % slot, "Slot %d" % slot, _summary(slot),
				_mode == "load" and SaveGame.slot_info(slot).is_empty(), pick)
		if used:
			var delete := _make_button("Delete", _ask_first.bind("delete_%d" % slot,
					StoryText.text("titles", "delete_ask") % slot, "delete_keep", "delete_yes", _delete.bind(slot)))
			delete.custom_minimum_size.x = 120.0
			delete.add_theme_font_size_override("font_size", 15)
			_buttons["delete_%d" % slot] = delete
			row.add_child(delete)
	_buttons["back"] = _make_button("Back", func() -> void: show_list(""))
	_list.add_child(_buttons["back"])


## One line of the list: the button that picks it and what it holds.
func _add_row(id: String, title: String, detail: String, off: bool, action: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var button := _make_button(title, func() -> void: action.call())
	button.custom_minimum_size.x = 170.0
	button.disabled = off
	_buttons[id] = button
	row.add_child(button)
	var label := HudStyle.text(detail, 16, HudStyle.TEXT_DIM, "label")
	label.custom_minimum_size.x = 640.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_details[id] = label
	row.add_child(label)
	_list.add_child(row)
	return row


## What tells one save from another, or why it cannot be loaded.
func _summary(slot: int) -> String:
	var status := SaveGame.status(slot)
	var info := SaveGame.slot_info(slot)
	if info.is_empty():
		return StoryText.text("titles", "slot_empty" if status == "empty" else "save_" + status)
	var parts: Array[String] = ["chapter %d" % info["chapter"]]
	for chapter: Dictionary in StoryDirector.chapters():
		if int(chapter["n"]) == info["chapter"]:
			parts[0] += ": " + str(chapter["title"])
	parts.append("%d/%d sites" % [info["sites_explored"], GameState.sites.size()])
	parts.append("%.1f km" % (info["distance_m"] / 1000.0))
	var minutes := int(info["play_s"] / 60.0)
	if minutes >= 60:
		parts.append("%d h %02d min" % [minutes / 60, minutes % 60])
	elif info["play_s"] > 0.0:
		parts.append("%d min" % minutes)
	var when := Time.get_datetime_dict_from_unix_time(int(info["saved_at"]) + _utc_offset_s())
	parts.append("saved %d %s %02d:%02d" % [when["day"], MONTHS[when["month"] - 1], when["hour"], when["minute"]])
	if status == "backup":
		parts.append(StoryText.text("titles", "save_backup"))
	return " · ".join(parts)


func _ask_first(from: String, question: String, no: String, yes: String, on_yes: Callable) -> void:
	_asked_from = from
	_on_yes = on_yes
	_ask.text = question
	(_buttons["keep"] as Button).text = StoryText.text("titles", no).to_upper()
	(_buttons["replace"] as Button).text = StoryText.text("titles", yes).to_upper()
	_confirm.visible = true
	_list.visible = false
	_focus("keep")


func _delete(slot: int) -> void:
	SaveGame.delete_slot(slot)
	# Load with nothing left to load has nothing to show.
	show_list("" if _mode == "load" and SaveGame.latest_slot() == 0 else _mode)


## F1 / Shift+Enter (Main.skip).
func proceed() -> void:
	start_new_game()


func show_settings(on: bool) -> void:
	_settings.visible = on
	_menu.visible = not on
	if is_inside_tree():
		var back: Button = _settings.get_node("Back")
		(back if on else _buttons["settings"] as Button).grab_focus.call_deferred()


func _build_space() -> void:
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var screen := TextureRect.new()
	screen.texture = _view.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)

	var root := Node3D.new()
	_view.add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("010208")
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.environment.glow_enabled = true
	env.environment.glow_intensity = 0.9
	env.environment.glow_bloom = 0.05
	env.environment.glow_hdr_threshold = 0.7
	root.add_child(env)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.position = Vector3(0.0, 0.55, 2.75)
	root.add_child(_cam)
	_cam.current = true

	# The tilt sits on a pivot so the planet turns about its own axis. The ground,
	# then the cloud deck and the air as shells around it, turning with it.
	var pivot := Node3D.new()
	pivot.position = Vector3(0.68, -0.08, 0.0)
	pivot.rotation.z = deg_to_rad(-18.0)
	root.add_child(pivot)
	_earth = _sphere(1.0, 192, SHADER, 0)
	var ground := _earth.material_override as ShaderMaterial
	ground.set_shader_parameter("day_map", DAY_MAP)
	ground.set_shader_parameter("lights_water", LIGHTS_WATER)
	pivot.add_child(_earth)
	_clouds = _sphere(CLOUD_RADIUS, 192, CLOUDS, 1)
	_earth.add_child(_clouds)
	_air = _sphere(AIR_RADIUS, 128, AIR, 2)
	(_air.material_override as ShaderMaterial).set_shader_parameter("air_radius", AIR_RADIUS)
	pivot.add_child(_air)
	_apply_quality()
	GameState.camera_tier_changed.connect(_on_quality_changed)

	# Stars: a shell of small bright points behind the planet.
	var star := QuadMesh.new()
	star.size = Vector2(0.03, 0.03)
	var star_mat := StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	star_mat.vertex_color_use_as_albedo = true
	star.material = star_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = star
	mm.instance_count = 900
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in mm.instance_count:
		var p := Vector3(rng.randf_range(-22.0, 22.0), rng.randf_range(-12.0, 14.0), rng.randf_range(-24.0, -16.0))
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.4, 1.4)), p))
		var b := pow(rng.randf(), 3.0) * 1.4 + 0.15
		mm.set_instance_color(i, Color(b, b, b * rng.randf_range(0.9, 1.15)))
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	root.add_child(stars)


func _sphere(radius: float, segments: int, shader: Shader, priority: int) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = segments >> 1
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = priority  # ground, then clouds, then the air over both
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The Earth's detail follows the graphics quality: fewer noise octaves and
## air samples on Low and Medium, more on Ultra.
func _apply_quality() -> void:
	var q := clampi(GraphicsSettings.level(), 0, 3)
	var octaves: int = [4, 5, 7, 8][q]
	for mi: MeshInstance3D in [_earth, _clouds]:
		(mi.material_override as ShaderMaterial).set_shader_parameter("terrain_octaves", octaves)
	(_air.material_override as ShaderMaterial).set_shader_parameter("steps", [8, 12, 16, 24][q])


func _on_quality_changed(_tier: int) -> void:
	_apply_quality()


func _build_menu() -> void:
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 6)
	column.position = Vector2(96.0, 0.0)
	add_child(column)
	column.add_child(HudStyle.text("Earth · Mars", 15, HudStyle.AMBER, "caps"))
	column.add_child(HudStyle.text(Strings.GAME_TITLE, 92, HudStyle.TEXT, "bold"))
	column.add_child(HudStyle.text(StoryText.text("titles", "tagline"), 22, HudStyle.TEXT_DIM, "label"))
	var gap := Control.new()
	gap.custom_minimum_size.y = 48.0
	column.add_child(gap)

	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 4)
	column.add_child(_menu)
	_add_item("new", "New game", ask_new_game)
	_add_item("load", "Load game", func() -> void: show_list("load"))
	_add_item("settings", "Settings", func() -> void: show_settings(true))
	_add_item("quit", "Quit", func() -> void: get_tree().quit())
	var slot := MarginContainer.new()  # indented to the menu items' text
	slot.add_theme_constant_override("margin_left", 16)
	_note = HudStyle.text("", 12, HudStyle.TEXT_DIM, "caps")
	slot.add_child(_note)
	_menu.add_child(slot)
	_menu.move_child(slot, (_buttons["load"] as Button).get_index() + 1)
	_refresh_note()

	_list = VBoxContainer.new()
	_list.visible = false
	_list.add_theme_constant_override("separation", 2)
	column.add_child(_list)

	_confirm = VBoxContainer.new()
	_confirm.visible = false
	_confirm.add_theme_constant_override("separation", 4)
	column.add_child(_confirm)
	_ask = HudStyle.text("", 18, HudStyle.AMBER, "label")
	_confirm.add_child(_ask)
	_buttons["keep"] = _make_button("", func() -> void: show_list(_mode, _asked_from))
	_buttons["replace"] = _make_button("", func() -> void: _on_yes.call())
	_confirm.add_child(_buttons["keep"])
	_confirm.add_child(_buttons["replace"])

	_settings = VBoxContainer.new()
	_settings.visible = false
	_settings.add_theme_constant_override("separation", 10)
	column.add_child(_settings)
	_settings.add_child(HudStyle.text("Settings", 15, HudStyle.CYAN, "caps"))
	_settings.add_child(HudStyle.text("Master volume", 16, HudStyle.TEXT, "label"))
	var volume := HSlider.new()
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	_volume = volume
	volume.custom_minimum_size.x = 320.0
	volume.value_changed.connect(func(v: float) -> void: Controls.settings_menu.set_volume("master", v))
	volume.drag_ended.connect(func(_changed: bool) -> void: Controls.settings_menu.release_volume("master"))
	# the Esc menu may have moved it meanwhile
	Controls.settings_menu.closed.connect(func() -> void:
		_volume.set_value_no_signal(db_to_linear(AudioServer.get_bus_volume_db(0))))
	_settings.add_child(volume)
	_settings.add_child(_make_button("Graphics & FPS", func() -> void: Controls.settings_menu.open()))
	_settings.add_child(HudStyle.text("Dev panel: the key left of 1 · delay: - and =", 14, HudStyle.TEXT_DIM, "label"))
	var back := _make_button("Back", func() -> void: show_settings(false))
	back.name = "Back"
	_settings.add_child(back)


## Whether Load has anything to offer, and the note under it: the slot saved
## last, or what is wrong with the saves.
func _refresh_note() -> void:
	var latest := SaveGame.latest_slot()
	(_buttons["load"] as Button).disabled = latest == 0
	var text := "no saved game yet"
	var status := SaveGame.status(latest) if latest > 0 else "empty"
	for slot in range(1, SaveGame.SLOTS + 1):
		if latest == 0 and status == "empty":
			status = SaveGame.status(slot)
	if status in ["backup", "damaged", "newer"]:
		text = StoryText.text("titles", "save_" + status)
	elif latest > 0:
		var info := SaveGame.slot_info(latest)
		var when := Time.get_datetime_dict_from_unix_time(int(info["saved_at"]) + _utc_offset_s())
		var stock: Dictionary = info["economy"]
		text = "slot %d · %02d:%02d · iron %d · ice %d · lumenite %d" % [latest, when["hour"], when["minute"],
				int(stock.get("iron", 0)), int(stock.get("ice", 0)), int(stock.get("lumenite", 0))]
	_note.text = text
	HudStyle.recolor(_note, HudStyle.AMBER if status in ["backup", "damaged", "newer"] else HudStyle.TEXT_DIM)


func _add_item(id: String, text: String, action: Callable) -> void:
	var b := _make_button(text, action)
	_buttons[id] = b
	_menu.add_child(b)


## A boxless menu item: spaced caps, a cyan accent bar while focused or hovered.
func _make_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(320.0, 38.0)
	b.add_theme_font_override("font", HudStyle.font("caps_bold", 22))
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", HudStyle.TEXT)
	b.add_theme_color_override("font_hover_color", HudStyle.CYAN)
	b.add_theme_color_override("font_focus_color", HudStyle.CYAN)
	b.add_theme_color_override("font_pressed_color", HudStyle.CYAN)
	b.add_theme_color_override("font_disabled_color", Color(HudStyle.TEXT, 0.3))
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 16.0
	for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, pad)
	b.draw.connect(func() -> void:
		if b.has_focus() or b.is_hovered():
			b.draw_rect(Rect2(0.0, 8.0, 3.0, b.size.y - 16.0), HudStyle.CYAN))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			b.grab_focus())
	b.pressed.connect(action)
	return b


func _utc_offset_s() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


func _fit() -> void:
	_view.size = Vector2i(size.round()) if size.x > 0.0 else Vector2i(1600, 900)
	var column: Control = get_node("Column")
	column.position.y = size.y * 0.24
