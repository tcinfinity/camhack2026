extends "res://tests/TestCase.gd"
## Graphics quality levels (GraphicsSettings): Low, Medium, High and Ultra each
## change what the lit camera tiers show, Mk I keeps its look, and a change
## re-applies the scene's look at once without compounding it.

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


func test_there_are_four_levels_with_rising_cost() -> void:
	check_eq(GraphicsSettings.QUALITY_NAMES.size(), 4, "Low, Medium, High, Ultra")
	check_eq(GraphicsSettings.PRESETS.size(), 4, "one preset each")
	for i in range(1, 4):
		var a: Dictionary = GraphicsSettings.PRESETS[i - 1]
		var b: Dictionary = GraphicsSettings.PRESETS[i]
		check(int(b["shadow_size"]) >= int(a["shadow_size"]), "shadows grow at %d" % i)
		check(float(b["particles"]) >= float(a["particles"]), "dust grows at %d" % i)


func test_low_drops_occlusion_and_volumetric_fog_on_a_lit_tier() -> void:
	GameState.camera_tier = 4
	_set_quality(GraphicsSettings.LOW)
	var env: MarsEnvironment = _add(MarsEnvironment.new())
	check(not env.environment.ssao_enabled, "no SSAO on Low")
	check(not env.environment.volumetric_fog_enabled, "no volumetric fog on Low")
	check(not env.environment.ssil_enabled, "no SSIL on Low")
	_set_quality(GraphicsSettings.MEDIUM)
	check(env.environment.ssao_enabled, "SSAO back on Medium")
	check(env.environment.volumetric_fog_enabled, "fog back on Medium")


func test_high_is_the_tuned_look_and_ultra_adds_to_it() -> void:
	GameState.camera_tier = 4
	_set_quality(GraphicsSettings.HIGH)
	var env: MarsEnvironment = _add(MarsEnvironment.new())
	var we: WorldEnvironment = env.get_node("WorldEnvironment")
	var high_scatter := env.environment.fog_sun_scatter
	check(not env.environment.ssil_enabled, "no SSIL on High")
	check(we.camera_attributes == null, "no depth of field on High")
	check_near(env.environment.fog_aerial_perspective, 0.0, 0.001, "no aerial haze on High")
	_set_quality(GraphicsSettings.ULTRA)
	check(env.environment.ssil_enabled, "bounce light on Ultra")
	check(we.camera_attributes is CameraAttributesPractical \
		and (we.camera_attributes as CameraAttributesPractical).dof_blur_far_enabled, "far blur on Ultra")
	check(env.environment.fog_aerial_perspective > 0.0, "aerial haze on Ultra")
	check(env.environment.fog_sun_scatter > high_scatter, "stronger sun scatter on Ultra")
	check(env.environment.get_glow_level(6) > 0.0, "wide sun halo on Ultra")
	_set_quality(GraphicsSettings.HIGH)
	check(we.camera_attributes == null, "the blur goes again")
	check_near(env.environment.fog_sun_scatter, high_scatter, 0.0001, "High restored exactly")
	check_near(env.environment.get_glow_level(6), 0.0, 0.0001, "halo off again")


func test_mk_i_keeps_its_flat_look_on_low_only() -> void:
	GameState.camera_tier = 1
	_set_quality(GraphicsSettings.LOW)
	var env: MarsEnvironment = _add(MarsEnvironment.new())
	check_eq(env.tier, 1, "Low draws the Mk I camera as it is")
	check(not env.environment.ssil_enabled, "flat rig on Low")
	_set_quality(GraphicsSettings.ULTRA)
	check_eq(env.tier, 4, "Ultra draws even the Mk I camera at full quality")
	check(env.environment.ssil_enabled, "with the Ultra rig")


func test_the_quality_sets_the_least_picture_a_camera_shows() -> void:
	for q in 4:
		GraphicsSettings.current.quality = q
		check_eq(GraphicsSettings.look_tier(1), [1, 2, 3, 4][q], "Mk I drawn at level %d" % q)
		check_eq(GraphicsSettings.look_tier(4), 4, "a better camera is never drawn worse")
	GraphicsSettings.current.quality = GraphicsSettings.MEDIUM
	check_eq(GraphicsSettings.look_tier(3), 3, "Mk III stays Mk III on Medium")


func test_high_and_ultra_burn_the_sun_through_warm_dust() -> void:
	GameState.camera_tier = 4
	_set_quality(GraphicsSettings.MEDIUM)
	var env: MarsEnvironment = _add(MarsEnvironment.new())
	var sky: ShaderMaterial = env.environment.sky.sky_material
	var blue: Color = MarsEnvironment.WARM_SKY["halo_color"][0]
	check((sky.get_shader_parameter("halo_color") as Color).is_equal_approx(blue), "blue halo on Medium")
	_set_quality(GraphicsSettings.ULTRA)
	check(float(sky.get_shader_parameter("glare_strength")) > 0.4, "a big warm glare on Ultra")
	check(not (sky.get_shader_parameter("halo_color") as Color).is_equal_approx(blue), "no blue halo")
	_set_quality(GraphicsSettings.LOW)
	check((sky.get_shader_parameter("halo_color") as Color).is_equal_approx(blue), "blue again on Low")


func test_a_recoloured_sky_is_left_to_its_scene() -> void:
	GameState.camera_tier = 4
	_set_quality(GraphicsSettings.MEDIUM)
	var env: MarsEnvironment = _add(MarsEnvironment.new())
	env.environment.fog_light_color = Color.AQUA   # e.g. PolarLook
	_set_quality(GraphicsSettings.ULTRA)
	check(env.environment.fog_light_color.is_equal_approx(Color.AQUA), "the scene's haze is kept")


func test_the_hud_names_the_camera_and_the_picture_drawn() -> void:
	GameState.camera_tier = 1
	_set_quality(GraphicsSettings.ULTRA)
	var panel: Variant = HUD.get("_link_panel")
	if panel == null:
		for n in HUD.find_children("*", "LinkPanel", true, false):
			panel = n
	check(panel != null, "the link panel exists")
	if panel == null:
		return
	panel._show_tier(1)
	check_eq(panel._tier_name.text, "CAM MK I", "the camera you own")
	check_eq(panel._tier_label.text, str(Tuning.CAMERA_TIERS[3]["label"]), "drawn native on Ultra")


func test_changing_quality_does_not_compound_the_run_tweaks() -> void:
	GameState.camera_tier = 4
	_set_quality(GraphicsSettings.HIGH)
	var root: Node3D = _add(Node3D.new())
	var env := MarsEnvironment.new()
	root.add_child(env)
	var cam := Camera3D.new()
	root.add_child(cam)
	var air := RunAtmosphere.new()
	root.add_child(air)
	air.setup(env, cam)
	var first := env.environment.volumetric_fog_density
	_set_quality(GraphicsSettings.ULTRA)
	_set_quality(GraphicsSettings.HIGH)
	check_near(env.environment.volumetric_fog_density, first, 0.000001, "same density after a round trip")


func test_ultra_adds_ground_dust_layers_and_low_thins_the_motes() -> void:
	GameState.camera_tier = 4
	_set_quality(GraphicsSettings.HIGH)
	var root: Node3D = _add(Node3D.new())
	var env := MarsEnvironment.new()
	root.add_child(env)
	var cam := Camera3D.new()
	root.add_child(cam)
	var air := RunAtmosphere.new()
	root.add_child(air)
	air.setup(env, cam)
	var motes: CPUParticles3D = air.get_node("Motes")
	check_eq(motes.amount, RunAtmosphere.MOTES, "all motes on High")
	check(air.get_node_or_null("GroundDrift") == null, "no ground drift on High")
	_set_quality(GraphicsSettings.ULTRA)
	check(air.get_node_or_null("GroundDrift") != null, "ground drift on Ultra")
	check(air.get_node_or_null("DustVeils") != null, "dust banks on Ultra")
	_set_quality(GraphicsSettings.LOW)
	check(motes.amount < RunAtmosphere.MOTES, "fewer motes on Low")
	await tree.process_frame
	check(air.get_node_or_null("GroundDrift") == null, "the Ultra layers go on Low")


func test_ground_detail_follows_the_quality() -> void:
	GameState.camera_tier = 4
	_set_quality(GraphicsSettings.LOW)
	var root: Node3D = _add(Node3D.new())
	var env := MarsEnvironment.new()
	root.add_child(env)
	var cam := Camera3D.new()
	root.add_child(cam)
	var air := RunAtmosphere.new()
	root.add_child(air)
	air.setup(env, cam)
	var ground := RunRoad.instance(ArrayMesh.new())
	_nodes.append(ground)
	var mat: ShaderMaterial = ground.material_override
	_set_quality(GraphicsSettings.LOW)
	check_eq(int(mat.get_shader_parameter("detail")), 0, "plain ground on Low")
	_set_quality(GraphicsSettings.ULTRA)
	check_eq(int(mat.get_shader_parameter("detail")), 3, "Martian dirt on Ultra")


func test_ultra_wheels_throw_dirt_and_leave_tracks() -> void:
	_set_quality(GraphicsSettings.HIGH)
	var dust: RunDust = _add(RunDust.new())
	check(dust.get_node_or_null("Billow") == null, "no track cloud on High")
	check(dust.get_node_or_null("Tracks") == null, "no tyre tracks on High")
	_set_quality(GraphicsSettings.ULTRA)
	check(dust.get_node_or_null("Billow") != null, "a track dust cloud on Ultra")
	check(dust.get_node_or_null("Clods") != null, "dirt clods on Ultra")
	var tracks: RunTracks = dust.get_node_or_null("Tracks")
	check(tracks != null, "tyre tracks on Ultra")
	if tracks == null:
		return
	for i in 40:
		dust.follow(Vector3(0.0, 0.0, -i * 0.5), 12.0, false)
	check(tracks.sample_count() > 30, "the tracks keep up with the rover")
	check(tracks.mesh.get_surface_count() == 1, "and are drawn")
	var box := tracks.get_aabb()
	check(box.size.z > 15.0, "over the distance driven (%.1f m)" % box.size.z)
	check(absf(box.get_center().x) < 0.5 and box.size.x > 2.0, "under both wheel lines")
	for i in 400:
		dust.follow(Vector3(0.0, 0.0, -20.0 - i * 0.5), 12.0, false)
	check(tracks.get_aabb().size.z <= RunTracks.LENGTH_M + 1.0, "they fade out behind")
	# Put down far to the side (a restart): no ribbon across the gap.
	dust.follow(Vector3(30.0, 0.0, -240.0), 12.0, false)
	dust.follow(Vector3(30.0, 0.0, -241.0), 12.0, false)
	check(tracks.longest_segment() < RunTracks.JUMP_M, "a jump breaks the tracks")


func test_the_graphics_argument_picks_a_level() -> void:
	var g := GraphicsSettings.new()
	g.quality = 2
	g._arg_override()   # no --graphics in the test run
	check_eq(g.quality, 2, "unchanged without the argument")


func test_feed_aa_follows_the_quality_on_the_native_tier_only() -> void:
	_set_quality(GraphicsSettings.LOW)
	check_eq(FeedView._quality_aa("msaa2"), "fxaa", "FXAA on Low")
	_set_quality(GraphicsSettings.ULTRA)
	check_eq(FeedView._quality_aa("msaa2"), "msaa4", "4x MSAA on Ultra")
	check_eq(FeedView._quality_aa("fxaa"), "fxaa", "Mk III keeps its own")
	check_eq(FeedView._quality_aa(""), "", "the low tiers keep theirs")


# --- every other part of the game (GraphicsQuality) ----------------------------

func _scene_env() -> Environment:
	var env := Environment.new()
	env.ssao_enabled = true
	env.volumetric_fog_enabled = true
	env.glow_enabled = true
	env.glow_bloom = 0.1
	return env


func test_a_scene_environment_follows_the_quality_and_comes_back() -> void:
	var env := _scene_env()
	GraphicsQuality.apply_environment(env, GraphicsSettings.LOW)
	check(not env.ssao_enabled and not env.volumetric_fog_enabled, "Low drops AO and fog")
	check_near(env.glow_bloom, 0.0, 0.0001, "and bloom")
	GraphicsQuality.apply_environment(env, GraphicsSettings.ULTRA)
	check(env.ssao_enabled and env.volumetric_fog_enabled, "back on Ultra")
	check(env.ssil_enabled, "bounce light on Ultra where the scene uses AO")
	check(env.get_glow_level(6) > 0.0, "a wide halo on Ultra where it glows")
	GraphicsQuality.apply_environment(env, GraphicsSettings.HIGH)
	check(env.ssao_enabled and not env.ssil_enabled, "High is the scene as authored")
	check_near(env.glow_bloom, 0.1, 0.0001, "bloom restored")
	check_near(env.get_glow_level(6), 0.0, 0.0001, "halo off on High")


func test_a_scene_writing_its_own_value_wins_over_the_old_one() -> void:
	var env := _scene_env()
	GraphicsQuality.apply_environment(env, GraphicsSettings.LOW)
	env.ssao_enabled = false   # e.g. the hub switching to the Mk I feed
	GraphicsQuality.authored(env, ["ssao_enabled"])
	GraphicsQuality.apply_environment(env, GraphicsSettings.HIGH)
	check(not env.ssao_enabled, "the scene's newer choice is kept")
	env.ssao_enabled = true    # and back to a lit tier
	GraphicsQuality.authored(env, ["ssao_enabled"])
	GraphicsQuality.apply_environment(env, GraphicsSettings.LOW)
	GraphicsQuality.apply_environment(env, GraphicsSettings.HIGH)
	check(env.ssao_enabled, "restored to that")


func test_particles_lights_and_views_scale_with_the_quality() -> void:
	var p := CPUParticles3D.new()
	p.amount = 100
	var burst := CPUParticles3D.new()
	burst.amount = 100
	burst.one_shot = true
	var lamp := OmniLight3D.new()
	lamp.shadow_enabled = true
	var view := SubViewport.new()
	view.msaa_3d = Viewport.MSAA_4X
	var own := CPUParticles3D.new()
	own.amount = 100
	own.set_meta(GraphicsQuality.MANAGED, true)
	for q in [GraphicsSettings.LOW, GraphicsSettings.ULTRA, GraphicsSettings.HIGH]:
		GraphicsSettings.current.quality = q
		for n: Node in [p, burst, lamp, view, own]:
			GraphicsQuality.apply_node(n)
		match q:
			GraphicsSettings.LOW:
				check_eq(p.amount, 40, "40 % of the particles on Low")
				check(not lamp.shadow_enabled, "no lamp shadows on Low")
				check_eq(view.msaa_3d, Viewport.MSAA_2X, "2x MSAA at most on Low")
				check(view.mesh_lod_threshold > 1.0, "coarser LOD on Low")
			GraphicsSettings.ULTRA:
				check_eq(p.amount, 130, "130 % on Ultra")
				check(lamp.shadow_enabled, "lamp shadows back")
				check_eq(view.msaa_3d, Viewport.MSAA_4X, "the view's own MSAA")
			GraphicsSettings.HIGH:
				check_eq(p.amount, 100, "as authored on High")
				check_near(view.mesh_lod_threshold, 1.0, 0.001, "default LOD on High")
		check_eq(burst.amount, 100, "one-shot bursts untouched")
		check_eq(own.amount, 100, "self-managed nodes untouched")
	for n: Node in [p, burst, lamp, view, own]:
		n.free()


func test_the_adapter_runs_in_every_scene() -> void:
	check(Controls.settings_menu.get_node_or_null("GraphicsQuality") != null,
		"SettingsMenu owns it, so every scene gets the quality")
	var gone := Node.new()
	gone.free()
	GraphicsQuality.apply_node(gone)   # a deferred call after the node went: no error
	GraphicsQuality.apply_node(null)
