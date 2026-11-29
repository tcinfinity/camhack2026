class_name Dressing
extends RefCounted
## Procedural background pieces for the Mars landscape (build prompt §3).
## Each builder returns a Node3D standing on y = 0. Meshes and materials are
## shared, so scattering hundreds of pieces stays cheap. Swap a builder for a
## real asset scene later without touching the placement code.

const GROUND_A := Color("c2643e")
const GROUND_B := Color("a04a2e")
const ROCK := ArtKit.BOULDER
const LAVA := Color("ff8a3d")
const LUMENITE := ArtKit.CRYSTAL
const KINDS: Array[String] = ["boulder", "boulder", "dirt", "dirt", "crater", "meteor"]

static var _meshes := {}
static var _materials := {}


static func make(kind: String, rng: RandomNumberGenerator) -> Node3D:
	match kind:
		"boulder":
			return _piece("lump", ROCK, Vector3(1, 0.7, 1) * rng.randf_range(0.8, 2.2), 0.3)
		"dirt":
			return _piece("cone", GROUND_B, Vector3(1, 0.5, 1) * rng.randf_range(1.5, 3.5), 0.0)
		"crater":
			var crater := _piece("ring", GROUND_B, Vector3.ONE * rng.randf_range(2.5, 5.0), 0.0)
			crater.add_child(_piece("disc", ROCK.lerp(GROUND_B, 0.5), Vector3(0.75, 1, 0.75), 0.0))
			return crater
		"meteor":
			var meteor := _piece("lump", ROCK, Vector3(1.4, 1.0, 1.2) * rng.randf_range(1.0, 1.6), 0.4)
			var crack := _piece("crack", LAVA, Vector3.ONE, 0.75)
			crack.rotation.y = rng.randf() * TAU
			meteor.add_child(crack)
			return meteor
		"crystals":
			var cluster := Node3D.new()
			for i in 3:
				var shard := _piece("shard", LUMENITE, Vector3(0.35, rng.randf_range(0.6, 1.1), 0.35), 0.0)
				shard.position = Vector3(-0.35 + 0.35 * i, shard.scale.y * 0.4, 0.0)
				shard.rotation.z = -0.3 + 0.3 * i
				cluster.add_child(shard)
			return cluster
		"hill":
			var tint := GROUND_A.lerp(GROUND_B, rng.randf())
			return _piece("hill", tint, Vector3(rng.randf_range(18, 34), rng.randf_range(4, 9),
				rng.randf_range(16, 30)), 0.0)
		"mesa":
			return _piece("mesa", GROUND_B.lerp(ROCK, 0.3), Vector3(rng.randf_range(20, 40),
				rng.randf_range(10, 18), rng.randf_range(14, 26)), 0.0)
	return Node3D.new()


## One shared mesh, scaled. `sink` pushes it into the ground by that share of its height.
static func _piece(mesh_id: String, color: Color, size: Vector3, sink: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(mesh_id)
	var glow := 2.5 if color == LAVA else (ArtKit.CRYSTAL_GLOW if color == LUMENITE else 0.0)
	mi.material_override = _material(color, glow)
	mi.scale = size
	mi.position.y = -sink * size.y * 0.5
	mi.visibility_range_end = Tuning.RUN_DRESSING_DRAW_M
	mi.visibility_range_end_margin = 25.0   # fades out instead of popping
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return mi


static func _mesh(id: String) -> Mesh:
	if _meshes.has(id):
		return _meshes[id]
	var m: Mesh
	match id:
		"lump":
			var s := SphereMesh.new()
			s.radial_segments = 20
			s.rings = 10
			s.radius = 0.5
			s.height = 1.0
			m = s
		"cone", "hill", "mesa", "ring", "disc":
			var c := CylinderMesh.new()
			c.radial_segments = 16 if id != "mesa" else 5
			c.rings = 1
			c.height = 1.0
			c.top_radius = {"cone": 0.1, "hill": 0.25, "mesa": 0.42, "ring": 0.5, "disc": 0.5}[id]
			c.bottom_radius = 0.5 if id != "ring" else 0.62
			if id == "ring":
				c.height = 0.35
			if id == "disc":
				c.height = 0.02
			m = c
		"shard":
			var p := PrismMesh.new()
			p.size = Vector3(1.0, 1.0, 1.0)
			m = p
		"crack":
			var b := BoxMesh.new()
			b.size = Vector3(0.9, 0.08, 0.12)
			m = b
	# Round shapes stay smooth for Mk IV; faceted ones (shards, cracks) stay flat.
	var out: Mesh = m if id in ["lump", "cone", "hill", "ring", "disc"] else LowPoly.flat(m)
	_meshes[id] = out
	return out


static func _material(color: Color, emission: float) -> StandardMaterial3D:
	var key := "%s/%s" % [color.to_html(), emission]
	if not _materials.has(key):
		var rim := 0.25 if color == ROCK else 0.0   # back-lit boulders keep a soft edge
		_materials[key] = ArtKit.material(color, 0.9, 0.0, emission, rim)
	return _materials[key]
