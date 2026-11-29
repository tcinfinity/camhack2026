class_name LavaViews
extends Node3D
## What the lava hazards look like: the arcing bomb and its flashing impact
## marker, the hot patch it leaves, the flow pouring across, and the ash veil.

const WARN := Color("ffe14d")   # warning markers: brighter than any lava behind them
const FLASH_HZ := 4.0
const ARC_M := 14.0
const LIFT := 0.1

var _veil: MeshInstance3D


## For drivers with their own rules (bosses): the item make(), animate() and
## strike() take, landing `seconds` from now. Set item.view to make()'s node.
static func spec(type: String, lanes: Array[int], at: float, seconds: float,
		side := "left") -> Dictionary:
	return {"type": type, "lanes": lanes, "side": side, "at": at, "state": LavaHazards.WARNED,
		"warned_at": Link.now, "strike_at": Link.now + seconds, "view": null}


## Flowing lava covering one lane from `from` to `to` metres (add it yourself).
func patch(level: RunLevel, lane: int, from: float, to: float) -> MeshInstance3D:
	return _sheet(level, RunRover.lane_x(lane), (from + to) * 0.5, Tuning.RUN_LANE_WIDTH - 0.3,
		(to - from) * 0.5, VolcanicLook.lava_material("cinder", Tuning.RUN_LANE_WIDTH, 0.4),
		LIFT + 0.02)


## The node for a warned item; its parts are animated by animate() and strike().
func make(item: Dictionary, level: RunLevel) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	match item["type"]:
		"lava_bomb":
			var targets := []
			for lane: int in item["lanes"]:
				var x := RunRover.lane_x(lane)
				var at: float = item["at"]
				var shadow: Node3D = preload("res://art/shadow.tscn").instantiate()
				shadow.position = _ground(level, x, at)
				root.add_child(shadow)
				var mark := _sheet(level, x, at, Tuning.RUN_LANE_WIDTH - 0.4,
					LavaRules.PATCH_HALF_M, _marker_material(), LIFT)
				root.add_child(mark)
				var patch := _sheet(level, x, at, Tuning.RUN_LANE_WIDTH - 0.5,
					LavaRules.PATCH_HALF_M, VolcanicLook.lava_material("cinder", 2.5, 0.2), LIFT + 0.02)
				patch.visible = false
				root.add_child(patch)
				var body: Node3D = preload("res://art/lava_bomb.tscn").instantiate()
				body.add_child(_trail())
				root.add_child(body)
				targets.append({"lane": lane, "body": body, "shadow": shadow, "mark": mark,
					"patch": patch, "end": _ground(level, x, at)})
			root.set_meta("targets", targets)
		"lava_flow":
			var from_right: bool = item["side"] == "right"
			var edge := Tuning.RUN_LANE_WIDTH * Tuning.RUN_LANES * 0.5
			var width: float = Tuning.RUN_LANE_WIDTH * item["lanes"].size() + 2.0
			var side := 1.0 if from_right else -1.0
			var centre := side * (edge + 2.0 - width * 0.5)
			var mark := _sheet(level, side * (edge - (width - 2.0) * 0.5), item["at"], width - 2.2,
				LavaRules.FLOW_HALF_M, _marker_material(), LIFT)
			root.add_child(mark)
			var flow := _sheet(level, centre, item["at"], width, LavaRules.FLOW_HALF_M,
				VolcanicLook.lava_material("cinder", LavaRules.FLOW_HALF_M * 2.0, 2.2), LIFT + 0.02,
				from_right)
			root.add_child(flow)
			root.set_meta("mark", mark)
			root.set_meta("flow", flow)
			root.set_meta("from", Vector3(side * width, 0.0, 0.0))
			flow.position = root.get_meta("from")
			flow.visible = false
	return root


## Every frame while warned or active. `origin` is where bombs leave from.
func animate(item: Dictionary, _level: RunLevel, origin: Vector3) -> void:
	var view: Node3D = item["view"]
	var lead: float = maxf(item["strike_at"] - item["warned_at"], 0.01)
	var k := clampf((Link.now - item["warned_at"]) / lead, 0.0, 1.0)
	var flash := 0.2 + 0.6 * float(fmod(Link.now * FLASH_HZ * (1.0 + k), 1.0) < 0.5)
	match item["type"]:
		"lava_bomb":
			for t: Dictionary in view.get_meta("targets"):
				if is_instance_valid(t["body"]):
					var body: Node3D = t["body"]
					body.position = origin.lerp(t["end"], k) + Vector3(0.0, ARC_M * 4.0 * k * (1.0 - k), 0.0)
					body.rotation = Vector3(k * 9.0, k * 5.0, 0.0)
					_alpha(t["mark"], flash)
		"lava_flow":
			var flow: Node3D = view.get_meta("flow")
			if item["state"] == LavaHazards.WARNED:
				_alpha(view.get_meta("mark"), flash)
			else:
				# it pours across in the first moment, then holds
				var pour := clampf((Link.now - item["strike_at"]) / Tuning.LAVA_POUR_S, 0.0, 1.0)
				flow.position = (view.get_meta("from") as Vector3) * (1.0 - pour)


## The bomb lands or the flow starts.
func strike(item: Dictionary) -> void:
	var view: Node3D = item["view"]
	match item["type"]:
		"lava_bomb":
			for t: Dictionary in view.get_meta("targets"):
				t["body"].queue_free()
				t["shadow"].visible = false
				t["mark"].visible = false
				t["patch"].visible = true
				view.add_child(_splash(t["end"]))
		"lava_flow":
			view.get_meta("mark").visible = false
			view.get_meta("flow").visible = true


## The ash around the feed: a noisy veil a few metres ahead of the camera.
func veil(amount: float, camera: Camera3D) -> void:
	if _veil == null:
		if amount <= 0.0:
			return
		var quad := QuadMesh.new()
		quad.size = Vector2(36.0, 22.0)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://art/volcanic/ash_veil.gdshader")
		mat.render_priority = -1   # command markers and warnings stay on top
		_veil = MeshInstance3D.new()
		_veil.mesh = quad
		_veil.material_override = mat
		_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_veil)
	_veil.visible = amount > 0.0
	(_veil.material_override as ShaderMaterial).set_shader_parameter("amount", amount)
	if camera != null:
		# beyond the rover, so the player keeps sight of it
		_veil.global_transform = camera.global_transform.translated_local(Vector3(0.0, 0.0, -13.0))


func _ground(level: RunLevel, x: float, d: float) -> Vector3:
	return Vector3(x, RunTerrain.height(level, x, d), -d)


## A strip following the ground, `width` across and 2 * `half` along the road.
## UV.x runs along the road, UV.y in metres across, so lava flows sideways when
## `reverse` picks the side it comes from.
func _sheet(level: RunLevel, x: float, at: float, width: float, half: float, mat: Material,
		lift: float, reverse := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := maxi(ceili(width / 0.6), 1)
	var rows := maxi(ceili(2.0 * half), 4)
	for c in columns:
		for r in rows:
			for v: Vector2i in [Vector2i(c, r), Vector2i(c, r + 1), Vector2i(c + 1, r + 1),
					Vector2i(c, r), Vector2i(c + 1, r + 1), Vector2i(c + 1, r)]:
				var px := x - width * 0.5 + width * v.x / columns
				var d := at - half + 2.0 * half * v.y / rows
				var along := px - x
				st.set_uv(Vector2(float(v.y) / rows, -along if reverse else along))
				st.add_vertex(Vector3(px, RunTerrain.height(level, px, d) + lift, -d))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _marker_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(WARN, 0.6)
	mat.disable_fog = true
	mat.render_priority = 1
	return mat


func _alpha(mark: MeshInstance3D, alpha: float) -> void:
	(mark.material_override as StandardMaterial3D).albedo_color.a = alpha


func _trail() -> CPUParticles3D:
	var trail := CPUParticles3D.new()
	trail.amount = 30
	trail.lifetime = 0.6
	trail.local_coords = false
	trail.gravity = Vector3(0.0, 1.0, 0.0)
	trail.scale_amount_min = 0.5
	trail.scale_amount_max = 1.2
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	quad.material = VolcanicCone.glow_material(Color("ff6a1f"), 2.0)
	trail.mesh = quad
	return trail


func _splash(at: Vector3) -> CPUParticles3D:
	var splash := CPUParticles3D.new()
	splash.position = at + Vector3(0.0, 0.3, 0.0)
	splash.one_shot = true
	splash.explosiveness = 1.0
	splash.amount = 50
	splash.lifetime = 0.9
	splash.direction = Vector3.UP
	splash.spread = 70.0
	splash.gravity = Vector3(0.0, -14.0, 0.0)
	splash.initial_velocity_min = 3.0
	splash.initial_velocity_max = 8.0
	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.28)
	quad.material = VolcanicCone.glow_material(Color("ff8a24"), 2.6)
	splash.mesh = quad
	return splash
