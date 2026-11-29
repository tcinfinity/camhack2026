extends "res://tests/TestCase.gd"
## The graphics quality in the scenes outside the Run (SceneLook): the Earth
## pad, the landing, the hub base, the Polar Rim and the cutscene sets each
## look different from Low to Ultra, re-apply at once on a change and never
## compound a value when the look is applied again.

const BaseWorld := preload("res://base/BaseWorld.gd")
const CaveSet := preload("res://cutscenes/sets/CaveSet.gd")

var _saved_quality := 2
var _saved_tier := 1
var _nodes: Array[Node] = []


func before() -> void:
	_saved_quality = GraphicsSettings.current.quality
	_saved_tier = GameState.camera_tier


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


func test_feed_floor_follows_the_quality() -> void:
	_set_quality(GraphicsSettings.LOW)
	check_eq(SceneLook.feed_quality(0.3), 0.3, "Low: the camera as it is")
	_set_quality(GraphicsSettings.HIGH)
	check(SceneLook.feed_quality(0.3) > 0.3, "High draws a far feed better")
	check_eq(SceneLook.feed_quality(0.9), 0.9, "never worse than the story's")
	_set_quality(GraphicsSettings.ULTRA)
	check_eq(SceneLook.feed_quality(0.3), 1.0, "Ultra: native HDR")


func test_motes_are_off_on_low_and_densest_on_ultra() -> void:
	_set_quality(GraphicsSettings.LOW)
	var p: CPUParticles3D = _add(SceneLook.motes(40, Vector3.ONE, Color.WHITE, 0.1, Vector3.RIGHT))
	check(not p.visible, "no motes on Low")
	_set_quality(GraphicsSettings.HIGH)
	check(p.visible, "motes on High (re-applied on the change)")
	check_eq(p.amount, 40, "High is the base amount")
	_set_quality(GraphicsSettings.ULTRA)
	var ultra := p.amount
	check(ultra > 40, "more on Ultra")
	SceneLook.set_motes(p)
	check_eq(p.amount, ultra, "applying again does not compound")


func test_earth_pad_ultra_adds_fire_and_haze_and_low_is_plain() -> void:
	_set_quality(GraphicsSettings.LOW)
	var pad: EarthPadWorld = _add(EarthPadWorld.new())
	check(not (pad.get("_haze") as MeshInstance3D).visible, "no heat haze on Low")
	check(pad.get("_cloud") == null, "no Ultra cloud on Low")
	check(pad.camera.attributes == null, "no far blur on Low")
	_set_quality(GraphicsSettings.ULTRA)
	check(pad.get("_cloud") != null, "the cloud over the pad on Ultra")
	check_eq((pad.get("_fireballs") as Array).size(), 2, "fire out of both ends of the trench")
	check(pad.camera.attributes != null, "a far blur on Ultra")
	check(pad.environment.fog_aerial_perspective > 0.0, "aerial haze on Ultra")
	var fog := pad.environment.fog_density
	pad.apply_quality()
	check_eq(pad.environment.fog_density, fog, "the haze does not thicken when applied again")
	check(fog < 0.3, "a light haze, never a wall")
	pad.update(1.0, 2.0, 0.5, 0.016)   # engines lit just off the mount
	check((pad.get("_cloud") as GPUParticles3D).emitting, "the cloud builds while the fire is on the deck")
	_set_quality(GraphicsSettings.HIGH)
	check(pad.get("_cloud") == null, "the Ultra layers go below Ultra")


func test_landing_storm_and_thruster_dust_by_quality() -> void:
	_set_quality(GraphicsSettings.LOW)
	var world: LandingWorld = _add(LandingWorld.new())
	var sheets: GPUParticles3D = world.get("_sheets")
	var ground: ShaderMaterial = world.get("_ground")
	check(not sheets.visible, "no storm sheets on Low")
	check_eq(int(ground.get_shader_parameter("detail")), 0, "plain ground on Low")
	check(world.get("_blast") == null, "no blast cloud on Low")
	_set_quality(GraphicsSettings.MEDIUM)
	check(sheets.visible, "storm sheets from Medium")
	var medium := sheets.amount
	_set_quality(GraphicsSettings.ULTRA)
	check(sheets.amount > medium, "a thicker storm on Ultra")
	check_eq(int(ground.get_shader_parameter("detail")), 3, "streaming sand on Ultra")
	check(world.get("_blast") != null, "the thrusters blast dust on Ultra")
	check(world.camera.far >= 1000.0, "a long view")
	var state := {"position": Vector3(0, 3.0, 0), "tilt": Vector2.ZERO, "level": 0.8, "engines": true,
		"wind": Vector2.ZERO, "outcome": ""}
	world.update(state, 0.016)
	check((world.get("_blast") as GPUParticles3D).emitting, "dust kicked up near the ground")
	check((world.get("_env") as MarsEnvironment).environment.fog_density < 1.0, "the storm never closes fully")


func test_base_lamps_and_haze_by_quality() -> void:
	_set_quality(GraphicsSettings.LOW)
	var base: Node3D = _add(BaseWorld.new())
	check(not (base.get("_halos") as Node3D).visible, "no lamp glow on Low")
	check((base.get("_lamp_lights") as Array).is_empty(), "no lamp light on Low")
	var low_motes: int = (base.get("_motes") as CPUParticles3D).amount
	_set_quality(GraphicsSettings.ULTRA)
	check((base.get("_halos") as Node3D).visible, "lamp glow on Ultra")
	check(not (base.get("_lamp_lights") as Array).is_empty(), "the lamps light the ground on Ultra")
	var motes: int = (base.get("_motes") as CPUParticles3D).amount
	check(motes > low_motes, "more dust in the air on Ultra")
	base.call("apply_tier", GameState.camera_tier)
	check_eq((base.get("_motes") as CPUParticles3D).amount, motes, "no compounding on a repeat")
	check((base.get("environment") as Environment).fog_depth_end >= 1000.0, "the haze is far out")
	_set_quality(GraphicsSettings.HIGH)
	check((base.get("_lamp_lights") as Array).is_empty(), "the lamp lights go below Ultra")


func test_polar_snow_detail_and_far_haze() -> void:
	_set_quality(GraphicsSettings.LOW)
	var env: MarsEnvironment = _add(MarsEnvironment.new())
	PolarLook.dress(env)
	var ground := PolarLook.ground_material()
	check_eq(int(ground.get_shader_parameter("detail")), 0, "plain snow on Low")
	var site: Dictionary = PolarSite.data()
	check(env.fog_end > float(site["fog"]["end"]), "the haze is pushed out past the site's")
	_set_quality(GraphicsSettings.ULTRA)
	check_eq(int(ground.get_shader_parameter("detail")), 3, "ripples and glints on Ultra")
	check(env.environment.fog_density < 1.0, "never a white wall")


func test_cutscene_sets_build_with_dust_and_depth() -> void:
	_set_quality(GraphicsSettings.ULTRA)
	var road: Node3D = _add(RoadsideSet.build())
	check(road.find_child("Motes", true, false) != null, "dust over the road")
	var cave: Node3D = _add(CaveSet.build())
	var lamp := cave.find_child("Lamp", true, false) as OmniLight3D
	check(lamp.shadow_enabled, "the lamp casts shadows")
