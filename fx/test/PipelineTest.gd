extends Node
## M0 check: a spinning flat-shaded placeholder rover in Mars fog, rendered
## through FeedView (320x180, dithered, 15-bit) with crisp HUD text on top.
##
## Run:     tools/godot.sh --path . res://fx/test/PipelineTest.tscn
## Capture: ... -- --capture=out/pipeline.png --capture-after=2.0
## The rover here is a stand-in; the real one lives in res://art/ (Worker B).

const GROUND_A := Color("c2643e")
const GROUND_B := Color("a04a2e")
const ROCK := Color("4e2617")
const BODY := Color("c9ccd4")
const PANEL := Color("3e64a6")
const WHEEL := Color("1c1a1e")
const CRYSTAL := Color("5ce1e6")
const SPIN_RAD_PER_S := 0.9

var _rover: Node3D


func _ready() -> void:
	var feed := FeedView.new()
	add_child(feed)
	var root := Node3D.new()
	root.name = "World3D"
	feed.world.add_child(root)
	root.add_child(MarsEnvironment.new())
	root.add_child(_ground())
	_scatter(root)
	_rover = _placeholder_rover()
	_rover.position = Vector3(0.0, 0.0, 0.0)
	root.add_child(_rover)

	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.far = 300.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 2.2, 5.6), Vector3(0.0, 1.5, 0.0))
	cam.current = true

	HUD.clear()
	HUD.set_mode("run")
	_overlay()


func _process(delta: float) -> void:
	_rover.rotate_y(SPIN_RAD_PER_S * delta)


func _placeholder_rover() -> Node3D:
	var rover := Node3D.new()
	rover.name = "PlaceholderRover"
	var body := BoxMesh.new()
	body.size = Vector3(1.5, 0.6, 2.0)
	rover.add_child(LowPoly.part(body, BODY, Vector3(0.0, 0.75, 0.0)))
	var panel := BoxMesh.new()
	panel.size = Vector3(1.7, 0.06, 1.5)
	rover.add_child(LowPoly.part(panel, PANEL, Vector3(0.0, 1.1, 0.1)))
	var mast := BoxMesh.new()
	mast.size = Vector3(0.1, 0.8, 0.1)
	rover.add_child(LowPoly.part(mast, BODY, Vector3(0.0, 1.5, -0.5)))
	var head := BoxMesh.new()
	head.size = Vector3(0.6, 0.16, 0.2)
	rover.add_child(LowPoly.part(head, BODY, Vector3(0.0, 1.95, -0.5)))
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.4
	wheel.bottom_radius = 0.4
	wheel.height = 0.3
	wheel.radial_segments = 6
	wheel.rings = 1
	for x: float in [-0.9, 0.9]:
		for z: float in [-0.7, 0.7]:
			var w := LowPoly.part(wheel, WHEEL, Vector3(x, 0.4, z))
			w.rotation_degrees.z = 90.0
			rover.add_child(w)
	return rover


## Flat ground with a different shade per triangle.
func _ground() -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell := 6.0
	var half := 24
	for ix in range(-half, half):
		for iz in range(-half, half):
			var p00 := Vector3(ix * cell, 0.0, iz * cell)
			var p10 := p00 + Vector3(cell, 0.0, 0.0)
			var p01 := p00 + Vector3(0.0, 0.0, cell)
			var p11 := p00 + Vector3(cell, 0.0, cell)
			for tri: Array in [[p00, p10, p11], [p00, p11, p01]]:
				st.set_color(GROUND_A.lerp(GROUND_B, rng.randf()))
				st.set_normal(Vector3.UP)
				for p: Vector3 in tri:
					st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = st.commit()
	var mat := LowPoly.material(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	mi.material_override = mat
	return mi


## Rocks, hills and a few crystals at increasing distance, to show the fog.
func _scatter(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 5
	cone.rings = 1
	for i in 46:
		var dist := rng.randf_range(5.0, 150.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * rng.randf_range(3.0 + dist * 0.08, 8.0 + dist * 0.7)
		var big := dist > 45.0
		var s := rng.randf_range(8.0, 22.0) if big else rng.randf_range(0.5, 1.8)
		var rock := LowPoly.part(cone, GROUND_B.lerp(ROCK, 0.25 if big else 1.0))
		rock.scale = Vector3(s * rng.randf_range(1.0, 1.8), s * rng.randf_range(0.5, 0.9), s)
		rock.position = Vector3(x, rock.scale.y * 0.5, -dist)
		rock.rotation.y = rng.randf() * TAU
		root.add_child(rock)
	var prism := PrismMesh.new()
	prism.size = Vector3(0.5, 0.9, 0.5)
	for p: Vector3 in [Vector3(-3.2, 0.45, -2.5), Vector3(3.6, 0.45, -6.0), Vector3(-5.0, 0.45, -12.0)]:
		root.add_child(LowPoly.part(prism, CRYSTAL, p, 0.5))


## Crisp full-resolution text over the feed, in the two HUD fonts.
func _overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(6 / 255.0, 10 / 255.0, 18 / 255.0, 0.72)
	style.border_color = Color(234 / 255.0, 242 / 255.0, 1.0, 0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(12.0)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.position = Vector2(48.0, -48.0)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(_text("PIPELINE TEST  ·  PLACEHOLDER ROVER", "res://hud/fonts/ChakraPetch-Medium.ttf", 16, Color("eaf2ff")))
	box.add_child(_text("FEED 320×180 · 15-BIT · BAYER 4×4", "res://hud/fonts/JetBrainsMono.ttf", 13, Color("a9b6cc")))


func _text(text: String, font_path: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", load(font_path))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
