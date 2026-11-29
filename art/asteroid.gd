extends Node3D
## An asteroid about 1 m across (scale it): one of AsteroidMesh's shapes with the
## rock shader. `debris` makes a grey metal chunk instead (climb-out debris).

const METAL := Color("8a8f99")

@export var debris := false

## Tumble, applied by LaunchField once per drawn frame.
var spin_axis := Vector3.UP
var spin_step := 0.02

static var _count := 0   # cycles the shapes; not the field's RNG (that is gameplay)


func _ready() -> void:
	if debris:
		var plate := BoxMesh.new()
		plate.size = Vector3(1.0, 0.25, 0.7)
		var p := LowPoly.part(plate, METAL)
		p.rotation = Vector3(0.6, 0.3, 0.9)
		add_child(p)
		var rod := BoxMesh.new()
		rod.size = Vector3(0.15, 0.9, 0.15)
		add_child(LowPoly.part(rod, METAL.darkened(0.3), Vector3(0.2, 0.1, 0.0)))
		return
	var n := _count
	_count += 1
	var body := MeshInstance3D.new()
	body.mesh = AsteroidMesh.get_mesh(n % AsteroidMesh.VARIANTS)
	body.material_override = AsteroidMesh.material()
	body.rotation = Vector3(n * 2.4, n * 1.7, n * 0.9)
	add_child(body)
	spin_axis = Vector3(sin(n * 1.9), cos(n * 1.3), sin(n * 0.7) * 0.6).normalized()
	spin_step = 0.006 + 0.003 * (n % 4)
