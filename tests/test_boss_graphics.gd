extends "res://tests/TestCase.gd"
## The boss fights' graphics quality (BossLook, the Mirror, the chase effects):
## the four presets look apart, Ultra is the richest, the air stays clear with
## a long view, and re-applying never compounds a value.

const MirrorFigure := preload("res://bosses/MirrorFigure.gd")

var _saved_quality := 2
var _saved_tier := 1
var _nodes: Array[Node] = []


func before() -> void:
	_saved_quality = GraphicsSettings.current.quality
	_saved_tier = GameState.camera_tier
	GameState.camera_tier = 3


func after() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()
	GameState.camera_tier = _saved_tier
	_set_quality(_saved_quality)


func _set_quality(q: int) -> void:
	GraphicsSettings.current.quality = q
	GraphicsSettings.current.apply(null)


func _add(n: Node) -> Node:
	tree.root.add_child(n)
	_nodes.append(n)
	return n


## A rig, a camera and a BossLook in `style`, as the fights build them.
func _look(style: String) -> BossLook:
	var world: Node3D = _add(Node3D.new())
	var env := MarsEnvironment.new()
	world.add_child(env)
	var camera := Camera3D.new()
	world.add_child(camera)
	var look := BossLook.new()
	world.add_child(look)
	look.setup(env, camera, style)
	return look


## What a quality draws: the numbers that set the picture.
func _picture(look: BossLook) -> Array:
	var e := look.env.environment
	return [e.glow_bloom, e.glow_hdr_threshold, e.fog_light_color, e.adjustment_contrast,
		e.adjustment_saturation, e.reflected_light_source, e.fog_aerial_perspective,
		e.volumetric_fog_density, e.fog_density, e.fog_depth_begin, e.fog_depth_end]


func test_each_preset_looks_different_in_every_style() -> void:
	for style: String in BossLook.STYLES:
		_set_quality(GraphicsSettings.LOW)
		var look := _look(style)
		var seen: Array = []
		for q in 4:
			_set_quality(q)
			check_eq(look.quality, q, "%s applied at %d" % [style, q])
			var now := _picture(look)
			check(not now in seen, "%s: quality %d looks like another" % [style, q])
			seen.append(now)


func test_reapplying_never_compounds() -> void:
	for q in 4:
		_set_quality(q)
		var look := _look("canyon")
		var first := _picture(look)
		look.env.apply_tier(GameState.camera_tier)   # the rig re-applies, then the look
		look.apply()
		check_eq(_picture(look), first, "the same picture at %d" % q)
		GameState.camera_tier_changed.emit(GameState.camera_tier)
		check_eq(_picture(look), first, "the same after the signal at %d" % q)


func test_the_air_is_clear_and_the_view_long() -> void:
	for style: String in BossLook.STYLES:
		for q in 4:
			_set_quality(q)
			var e := _look(style).env.environment
			check(e.fog_density <= 0.6, "%s fog is never a wall at %d" % [style, q])
			check(e.fog_depth_end >= 400.0 or style == "dusk", "%s fog ends far out" % style)
	var scenery := ChaseScenery.new()
	var camera := Camera3D.new()
	var world: Node3D = _add(Node3D.new())
	world.add_child(camera)
	world.add_child(scenery)
	scenery.setup(camera)
	check(scenery.env.environment.fog_depth_end >= 400.0, "the chase sees far")
	var arena := ChaseArena.new()
	arena.follow(1000.0)
	var to := -INF
	for copy: Node3D in arena.get_children():
		to = maxf(to, -copy.position.z + ChaseArena.loop_length())
	check(to >= 1000.0 + 400.0, "chase ground at least 400 m ahead")
	arena.free()


func test_ultra_adds_glints_and_low_removes_them() -> void:
	_set_quality(GraphicsSettings.ULTRA)
	var look := _look("canyon")
	check(look.find_child("Glints", false, false) != null, "glints on Ultra")
	check(look.env.environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY,
			"the sky reflects on Ultra")
	_set_quality(GraphicsSettings.LOW)
	await tree.process_frame
	check(look.find_child("Glints", false, false) == null, "no glints on Low")
	check(look.env.environment.glow_bloom == 0.0, "no bloom spill on Low")


func test_the_mirror_glass_and_light_follow_the_quality() -> void:
	var figure: Node3D = _add(MirrorFigure.new())
	var light: OmniLight3D = figure.find_child("CoreLight", true, false)
	check(light != null, "a core light")
	figure.set_quality(GraphicsSettings.LOW)
	check(not light.visible, "no light on Low")
	figure.set_quality(GraphicsSettings.HIGH)
	check(light.visible, "a light on High")
	var high_range := light.omni_range
	figure.set_quality(GraphicsSettings.ULTRA)
	check(light.omni_range > high_range, "reaches further on Ultra")
	check(light.has_meta(GraphicsQuality.MANAGED), "its own quality")


func test_blasts_grow_richer_with_quality() -> void:
	var parts: Array[int] = []
	for q in 4:
		_set_quality(q)
		var blast := ChaseBlast.spawn(_add(Node3D.new()), Vector3.ZERO)
		blast.set_process(false)
		parts.append(blast.get_child_count())
		var light := blast.find_child("Light", false, false) as OmniLight3D
		check((light != null) == (q >= GraphicsSettings.MEDIUM), "a light from Medium (%d)" % q)
		blast.set_progress(0.02)
		if light != null:
			check(light.light_energy > 0.0, "the light flashes at %d" % q)
			check(light.shadow_enabled == (q == GraphicsSettings.ULTRA), "shadows only on Ultra")
	check(parts[0] < parts[1], "Low draws less than Medium")
	check(parts[3] > parts[2], "Ultra draws more than High")


func test_hits_light_up_from_medium() -> void:
	for q in 4:
		_set_quality(q)
		var hit := ChaseHit.spawn(_add(Node3D.new()), Vector3.ZERO, true)
		hit.set_process(false)
		check((hit.find_child("Light", false, false) != null) == (q >= GraphicsSettings.MEDIUM),
				"a light from Medium (%d)" % q)
