class_name Splash
extends Control
## The first screen (CB-002 §1.1): a slow pan over Earth at night behind the
## title, with New Game, Load, Settings and Quit. Emits new_game / continue_game
## after preparing SaveGame state; Main decides where to go. Under --autoplay it
## presses New Game by itself. Over a saved game New Game asks first (not in
## --demo), and the note under Load says if the save is damaged. Owner: A.
##
## Run alone: tools/godot.sh --path . res://scenes/Splash.tscn

signal new_game
signal continue_game

const SHADER := preload("res://fx/earth_night.gdshader")

var _view: SubViewport
var _cam: Camera3D
var _earth: MeshInstance3D
var _menu: VBoxContainer
var _settings: VBoxContainer
var _confirm: VBoxContainer
var _note: Label
var _buttons := {}  # id -> Button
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
	_earth.rotation.y = 1.9 + _t * 0.018
	_cam.position = Vector3(sin(_t * 0.03) * 0.12, 0.55 + sin(_t * 0.05) * 0.03, 2.75)
	_cam.look_at(Vector3(-0.25, 0.62, 0.0))
	if not _chosen and GameState.has_arg("--autoplay") and _t >= Tuning.SPLASH_AUTO_S:
		start_new_game()


## New Game: a fresh save state, then on to the launch pad.
func start_new_game() -> void:
	if _chosen:
		return
	_chosen = true
	Audio.sfx("click")
	SaveGame.new_game()
	new_game.emit()
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://missions/launch/Launch.tscn")


## The menu's New Game: a saved game is only replaced if the player says so.
func ask_new_game() -> void:
	if GameState.demo_mode or not SaveGame.has_slot(SaveGame.AUTO_SLOT):
		start_new_game()
	else:
		_show_confirm(true)


func asking() -> bool:
	return _confirm.visible


## The line under Load.
func note() -> String:
	return _note.text


func _show_confirm(on: bool) -> void:
	_confirm.visible = on
	_menu.visible = not on
	if is_inside_tree():
		(_buttons["keep" if on else "new"] as Button).grab_focus.call_deferred()


## Load: restore the autosave slot, then on to the hub.
func start_load() -> bool:
	if _chosen or not SaveGame.load_slot(SaveGame.AUTO_SLOT):
		return false
	_chosen = true
	Audio.sfx("click")
	continue_game.emit()
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://scenes/Globe.tscn")
	return true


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

	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 192
	sphere.rings = 96
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	_earth = MeshInstance3D.new()
	_earth.mesh = sphere
	_earth.material_override = mat
	_earth.position = Vector3(0.68, -0.08, 0.0)
	_earth.rotation.z = deg_to_rad(-18.0)
	root.add_child(_earth)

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
	_add_item("load", "Load game", func() -> void: start_load())
	_add_item("settings", "Settings", func() -> void: show_settings(true))
	_add_item("quit", "Quit", func() -> void: get_tree().quit())
	var info := SaveGame.slot_info(SaveGame.AUTO_SLOT)
	var load_button: Button = _buttons["load"]
	load_button.disabled = info.is_empty()
	var note_text := "no saved game yet"
	var status := SaveGame.status(SaveGame.AUTO_SLOT)
	if status in ["backup", "damaged", "newer"]:
		note_text = StoryText.text("titles", "save_" + status)
	elif not info.is_empty():
		var when := Time.get_datetime_dict_from_unix_time(int(info["saved_at"]) + _utc_offset_s())
		var stock: Dictionary = info["economy"]
		note_text = "autosave %02d:%02d · iron %d · ice %d · lumenite %d" % [when["hour"], when["minute"],
				int(stock.get("iron", 0)), int(stock.get("ice", 0)), int(stock.get("lumenite", 0))]
	var slot := MarginContainer.new()  # indented to the menu items' text
	slot.add_theme_constant_override("margin_left", 16)
	_note = HudStyle.text(note_text, 12, HudStyle.AMBER if status in ["backup", "damaged", "newer"]
			else HudStyle.TEXT_DIM, "caps")
	slot.add_child(_note)
	_menu.add_child(slot)
	_menu.move_child(slot, load_button.get_index() + 1)

	_confirm = VBoxContainer.new()
	_confirm.visible = false
	_confirm.add_theme_constant_override("separation", 4)
	column.add_child(_confirm)
	_confirm.add_child(HudStyle.text(StoryText.text("titles", "new_game_ask"), 18, HudStyle.AMBER, "label"))
	for item: Array in [["keep", "new_game_keep", _show_confirm.bind(false)],
			["replace", "new_game_replace", start_new_game]]:
		_buttons[item[0]] = _make_button(StoryText.text("titles", item[1]), item[2])
		_confirm.add_child(_buttons[item[0]])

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
