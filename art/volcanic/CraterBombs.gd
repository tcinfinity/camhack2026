class_name CraterBombs
extends Node3D
## Bombs a cone keeps lobbing from its top: each flies a ballistic arc with a
## trail, splashes where it lands and leaves a puddle that cools to black.
## Scenery only: the landing points given never reach the road.

const FLIGHT_S := 3.2
const COOL_S := 2.6
const ARC_M := 13.0

var _from: Vector3
var _shots: Array[Dictionary] = []   # {to, offset, rock, trail, splash, puddle, mat, flying}
var _time := 0.0


## `from` the crater, `targets` where they come down (both in this node's space).
func _init(from: Vector3, targets: Array[Vector3], preset := "cinder", seed_value := 1) -> void:
	_from = from
	var look := VolcanicLook.preset(preset)
	for i in targets.size():
		var rock := LavaRock.new(0.75, seed_value + i)
		var trail := LavaSpray.smoke(1.5)
		rock.add_child(trail)
		add_child(rock)
		var splash := LavaSpray.splash(1.7)
		splash.position = targets[i]
		splash.emitting = false
		add_child(splash)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://art/volcanic/lava_sheet.gdshader")
		mat.set_shader_parameter("radial", true)
		mat.set_shader_parameter("half_size", Vector2(2.1, 2.1))
		for key: String in ["hot", "warm", "crust"]:
			mat.set_shader_parameter(key, VolcanicLook.colour(look["lava"][key]))
		var puddle := MeshInstance3D.new()
		puddle.mesh = _disc(2.8)
		puddle.material_override = mat
		puddle.position = targets[i] + Vector3(0.0, 0.25, 0.0)
		puddle.visible = false
		add_child(puddle)
		_shots.append({"to": targets[i], "offset": FLIGHT_S * 1.9 * i / targets.size(),
			"rock": rock, "trail": trail, "splash": splash, "puddle": puddle, "mat": mat,
			"flying": false})


## A point on the arc, k 0 at the crater .. 1 on the ground.
static func arc(from: Vector3, to: Vector3, k: float) -> Vector3:
	return from.lerp(to, k) + Vector3(0.0, ARC_M * 4.0 * k * (1.0 - k), 0.0)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_time += delta
	var cycle := FLIGHT_S + COOL_S + 0.4
	for s in _shots:
		var t := fposmod(_time - float(s["offset"]), cycle)
		var started := _time >= float(s["offset"])
		var flying := started and t < FLIGHT_S
		var rock: LavaRock = s["rock"]
		rock.visible = flying
		rock.sparks.emitting = flying
		(s["trail"] as CPUParticles3D).emitting = flying
		if flying:
			rock.position = arc(_from, s["to"], t / FLIGHT_S)
			rock.rotation = Vector3(t * 4.0, t * 2.3, 0.0)
		elif s["flying"]:
			(s["splash"] as CPUParticles3D).restart()
		s["flying"] = flying
		var landed := t - FLIGHT_S
		var puddle: MeshInstance3D = s["puddle"]
		puddle.visible = started and landed >= 0.0 and landed < COOL_S
		if puddle.visible:
			var mat: ShaderMaterial = s["mat"]
			mat.set_shader_parameter("front_m", lerpf(0.4, 1.0, minf(landed * 3.0, 1.0)))
			mat.set_shader_parameter("heat", 1.0 - smoothstep(0.3, COOL_S, landed))


## A flat grid with UVs in metres from its middle, for the puddle shader.
func _disc(half: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := 14
	for r in cells:
		for c in cells:
			for v: Vector2i in [Vector2i(c, r), Vector2i(c + 1, r), Vector2i(c + 1, r + 1),
					Vector2i(c, r), Vector2i(c + 1, r + 1), Vector2i(c, r + 1)]:
				var uv := Vector2(v) / cells * half * 2.0 - Vector2(half, half)
				st.set_uv(uv)
				st.add_vertex(Vector3(uv.x, 0.0, uv.y))
	return st.commit()
