extends Node
## M1 check: drive a cube under a 2 s delay. The solid cube is what Earth sees
## (Link.displayed_state); the cyan ghost is where the cube really is.
##
## Run:     tools/godot.sh --path . res://scenes/test/LinkDrive.tscn
## Keys:    WASD / arrows drive · F5 ghost · F2/F3 delay -/+ 0.5 s · F4 blackout
## Capture: ... -- --autodrive --capture=out/link.png --capture-after=4.0

const START_DELAY := 2.0
const SPEED := 4.0
const BOUNDS := Vector2(9.0, 6.0)
const GROUND := Color("a04a2e")
const GROUND_EDGE := Color("c2643e")
const CUBE := Color("c9ccd4")
const GHOST := Color(0.36, 0.88, 0.9, 0.7)
const TEXT := Color("eaf2ff")
const TEXT_DIM := Color("a9b6cc")
const AMBER := Color("ffb547")
const LABEL_FONT := "res://hud/fonts/ChakraPetch-Medium.ttf"
const NUMBER_FONT := "res://hud/fonts/JetBrainsMono.ttf"

var _true_pos := Vector3(0.0, 0.5, 0.0)
var _true_vel := Vector3.ZERO
var _axis := Vector2.ZERO
var _shown: MeshInstance3D
var _ghost: MeshInstance3D
var _readout: Label
var _autodrive := false
var _auto_t := 0.0


func _ready() -> void:
	_autodrive = GameState.has_arg("--autodrive")
	Link.reset(START_DELAY)
	Link.set_craft(self)
	Link.command_arrived.connect(_on_command_arrived)
	Debug.ghost_toggled.connect(func(_on: bool) -> void: _ghost.visible = not _ghost.visible)
	HUD.clear()
	HUD.set_mode("")
	_build_world()
	_build_overlay()


func get_true_state() -> Dictionary:
	return {"position": _true_pos, "velocity": _true_vel}


func _physics_process(delta: float) -> void:
	_read_input(delta)
	_true_pos += _true_vel * delta
	_true_pos.x = clampf(_true_pos.x, -BOUNDS.x, BOUNDS.x)
	_true_pos.z = clampf(_true_pos.z, -BOUNDS.y, BOUNDS.y)


func _process(_delta: float) -> void:
	var shown := Link.displayed_state()
	_shown.position = shown.get("position", Vector3(0.0, 0.5, 0.0))
	_ghost.position = _true_pos
	_readout.text = "Δt %.1f s    IN FLIGHT %d    PICTURE AGE %.1f s%s" % [
		Link.delay, Link.in_flight_commands().size(), Link.displayed_age(),
		"    LOSS OF SIGNAL %.0f s" % Link.blackout_remaining() if Link.is_blackout() else "",
	]


## Sends an `axis` command whenever the held direction changes. Never moves the cube directly.
func _read_input(delta: float) -> void:
	var axis := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if _autodrive:
		_auto_t += delta
		axis = Vector2.RIGHT if _auto_t < 1.5 else (Vector2.UP if _auto_t < 3.0 else Vector2.LEFT)
	axis = Vector2(signf(axis.x), signf(axis.y))
	if axis != _axis:
		_axis = axis
		Link.send({"type": "axis", "x": axis.x, "y": axis.y})


func _on_command_arrived(cmd: Dictionary) -> void:
	if cmd.get("type", "") == "axis":
		_true_vel = Vector3(cmd["x"], 0.0, cmd["y"]).limit_length(1.0) * SPEED


func _build_world() -> void:
	var feed := FeedView.new()
	add_child(feed)
	var root := Node3D.new()
	feed.world.add_child(root)
	root.add_child(MarsEnvironment.new())
	var ground := PlaneMesh.new()
	ground.size = Vector2(400.0, 400.0)
	root.add_child(LowPoly.part(ground, GROUND))
	var pad := BoxMesh.new()
	pad.size = Vector3(BOUNDS.x * 2.0 + 1.0, 0.04, BOUNDS.y * 2.0 + 1.0)
	root.add_child(LowPoly.part(pad, GROUND_EDGE))
	var cube := BoxMesh.new()
	_shown = LowPoly.part(cube, CUBE, _true_pos)
	root.add_child(_shown)
	_ghost = LowPoly.part(cube, Color.WHITE, _true_pos)
	var mat := LowPoly.material(GHOST, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost.material_override = mat
	_ghost.scale = Vector3.ONE * 1.08
	root.add_child(_ghost)
	var cam := Camera3D.new()
	cam.fov = 55.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 9.5, 11.5), Vector3(0.0, 0.0, 0.0))
	cam.current = true


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(6 / 255.0, 10 / 255.0, 18 / 255.0, 0.72)
	style.border_color = Color(234 / 255.0, 242 / 255.0, 1.0, 0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(14.0)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.position.y = 28.0
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var strip := PacketStrip.new()
	strip.custom_minimum_size = Vector2(620.0, 32.0)
	box.add_child(strip)
	_readout = _text("", NUMBER_FONT, 18, AMBER)
	_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_readout)
	var hints := _text("WASD DRIVE  ·  SOLID = WHAT EARTH SEES  ·  CYAN = TRUE POSITION (F5)  ·  F2/F3 DELAY  ·  F4 BLACKOUT",
			LABEL_FONT, 13, TEXT_DIM)
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hints)


func _text(text: String, font_path: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", load(font_path))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
