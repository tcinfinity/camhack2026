extends Control
## Title: a slow pan over Mars through the PS1 feed, the game title, and
## "PRESS SPACE". With --autoplay it starts by itself. Emits `start`. Owner: A.

signal start

var _t := 0.0
var _cam: Camera3D
var _press: Label
var _done := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var feed := FeedView.new()
	feed.glitch.rng.seed = 7
	add_child(feed)
	var root := Node3D.new()
	feed.world.add_child(root)
	root.add_child(MarsEnvironment.new())
	var ground := PlaneMesh.new()
	ground.size = Vector2(800.0, 800.0)
	root.add_child(LowPoly.part(ground, Color("a04a2e")))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.radial_segments = 5
	cone.rings = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 70:
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(20.0, 160.0)
		var s := rng.randf_range(4.0, 18.0) if dist > 60.0 else rng.randf_range(0.6, 2.0)
		var rock := LowPoly.part(cone, Color("4e2617").lerp(Color("c2643e"), clampf(dist / 160.0, 0.0, 0.7)))
		rock.scale = Vector3(s * 1.6, s * 0.5, s)
		rock.position = Vector3(cos(ang) * dist, s * 0.25, sin(ang) * dist)
		root.add_child(rock)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 400.0
	_cam.position = Vector3(0.0, 4.0, 0.0)
	root.add_child(_cam)
	_cam.current = true

	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.055, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title := HudStyle.label(Strings.GAME_TITLE, 104, HudStyle.TEXT, "bold")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_shadowed(title, 4))
	var tag := HudStyle.label(Strings.TAGLINE, 22, HudStyle.AMBER, "label")
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_shadowed(tag, 2))
	var gap := Control.new()
	gap.custom_minimum_size.y = 40.0
	box.add_child(gap)
	_press = HudStyle.label("PRESS SPACE", 16, HudStyle.CYAN, "caps")
	_press.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_shadowed(_press, 2))
	var foot := HudStyle.label("CAMHACK 2026 · OUT OF SYNC" + ("   ·   DEMO MODE" if GameState.demo_mode else ""),
			12, HudStyle.TEXT_DIM, "caps")
	foot.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	foot.grow_horizontal = Control.GROW_DIRECTION_BOTH
	foot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	foot.position.y -= 40.0
	add_child(_shadowed(foot, 1))
	HudStyle.ignore_mouse(self)


func _process(delta: float) -> void:
	_t += delta
	_cam.rotation.y = _t * 0.05
	_press.modulate.a = 0.5 + 0.5 * sin(_t * 3.0)
	if GameState.has_arg("--autoplay") and _t >= Tuning.TITLE_AUTO_START_S:
		_start()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_start()


func _start() -> void:
	if _done:
		return
	_done = true
	Audio.sfx("click")
	start.emit()


## Large text on the feed: a soft offset shadow (plates look boxy at this size).
func _shadowed(l: Label, offset: int) -> Label:
	l.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.055, 0.55))
	l.add_theme_constant_override("shadow_offset_x", offset)
	l.add_theme_constant_override("shadow_offset_y", offset)
	l.add_theme_constant_override("shadow_outline_size", offset * 2)
	return l
