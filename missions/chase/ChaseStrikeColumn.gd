extends ChaseEffect
## What a missile leaves to be seen from the chase camera, over fx/chase's
## ChaseBlast: a burst of light on the ground as it lands and a column of fire
## and dust that climbs well above the Echo and drifts apart. The view carries it
## along behind the chase, or the camera would be past it in half a second. Thinned, without the screen
## flash, when the feed must stay readable (ChaseEffect).

const DUST := preload("res://missions/chase/strike_dust.gdshader")
## Billows per quality, Low .. Ultra.
const BILLOWS: Array[int] = [14, 20, 26, 34]
const HEIGHT := 9.0
const SECONDS := 2.2
const LIGHT_S := 0.5
const DARK := Color("4a2418")
const PALE := Color("c98a62")
const LIGHT := Color("ffc27a")

var _billows: Array[MeshInstance3D] = []


static func spawn(parent: Node, at: Vector3, feed_glitch: GlitchFX = null) -> Node3D:
	var column: Node3D = (load("res://missions/chase/ChaseStrikeColumn.gd") as GDScript).new()
	column.position = at
	column.glitch = feed_glitch
	parent.add_child(column)
	return column


func _ready() -> void:
	duration = SECONDS
	_flash_peak = 0.35   # on top of the blast's
	var card := QuadMesh.new()
	card.size = Vector2(2.0, 2.0)
	for i in int(by_quality(BILLOWS)):
		var mat := ShaderMaterial.new()
		mat.shader = DUST
		mat.set_shader_parameter("seed", i * 7.31)
		var billow := ArtKit.part(card, mat)
		billow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		billow.extra_cull_margin = 4.0
		_billows.append(billow)
		add_child(billow)
	_add_light(LIGHT, 22.0, Vector3.UP * 2.5)
	_pose(0.0)


## How high the dust reaches now.
func top() -> float:
	var out := 0.0
	for billow in _billows:
		if billow.visible:
			out = maxf(out, billow.position.y + billow.scale.y)
	return out


func _pose(t: float) -> void:
	_set_light(9.0 * maxf(1.0 - t / LIGHT_S, 0.0) * _density())
	var n := _billows.size()
	for i in n:
		var share := float(i) / (n - 1)          # 0 the foot .. 1 the head
		var age := clampf(t / SECONDS, 0.0, 1.0)
		var rise := ease(clampf(t / (0.35 + 0.5 * share), 0.0, 1.0), 0.35)
		var turn := i * 2.399                    # golden angle: no rows
		# A skirt along the ground, a narrow stem and a wide head.
		var skirt := i % 4 == 0
		var spread := (0.5 + 1.7 * ease(age, 0.4)) if skirt \
				else (0.15 + 0.6 * share * share) * (1.0 + age * 0.6)
		var height := 0.35 if skirt else 0.4 + HEIGHT * 0.85 * share * rise + age * 1.2
		var billow := _billows[i]
		billow.position = Vector3(cos(turn) * spread, height, sin(turn) * spread * 0.6)
		billow.scale = Vector3.ONE * (0.45 + 0.6 * share + 0.55 * ease(age, 0.5))
		var colour := DARK.lerp(PALE, clampf(share * 0.6 + age * 0.7, 0.0, 1.0))
		colour.a = 0.96 * minf(t / 0.08, 1.0) * (1.0 - smoothstep(0.35, 1.0, age)) * _density()
		var mat := billow.material_override as ShaderMaterial
		mat.set_shader_parameter("colour", colour)
		mat.set_shader_parameter("glow", maxf(1.0 - t / 0.7, 0.0) * (1.0 - share * 0.7) * _density())
		billow.visible = colour.a > 0.01
