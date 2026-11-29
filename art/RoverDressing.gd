class_name RoverDressing
extends Node3D
## What a loadout looks like on the rover, driven by the "preview" key of
## data/chassis.json, modules.json and consumables.json:
##   {"parts": [RoverParts names], "bubble": "#rrggbb",
##    "plating": {"color": "#rrggbb", "metallic": 0..1, "roughness": 0..1}}
## Add it as a child of an art/rover.tscn instance and call dress():
##   var dressing := RoverDressing.new()
##   rover.add_child(dressing)
##   dressing.dress(Loadout.chassis, Loadout.modules, Loadout.consumables, false)
## Plating restyles the rover's own body meshes; everything else is a child of
## this node, so Run's ghost (direct mesh children of the rover) is unaffected.
## With `animate`, what is new fades in over FADE_S.

const FADE_S := 0.45
const ROVER := preload("res://art/rover.gd")
const BUBBLE := preload("res://art/rover_bubble.gdshader")
const BUBBLE_RADIUS := 1.9
const BUBBLE_SCALE := Vector3(1.0, 0.82, 1.08)
const BUBBLE_AT := Vector3(0, 1.05, 0)

var _parts := {}        # part name -> Node3D
var _bubble: MeshInstance3D
var _fading := {}       # Node3D (part or bubble) -> 0..1
var _originals := {}    # rover MeshInstance3D -> its own material
var _plated := {}       # original material -> the plated one now worn
var _plating := {}      # the spec now worn ({} = bare)
var _blend := {}        # plated material -> [from colour, to colour]
var _blend_k := 1.0


## Shows exactly this loadout. Module plating covers the chassis's own; of two
## modules, the later in the table wins.
func dress(chassis: String, modules: Array, consumables: Dictionary, animate := true) -> void:
	var specs: Array[Dictionary] = [_spec("chassis", chassis)]
	for id: String in Loadout.table("modules"):
		if id in modules:
			specs.append(_spec("modules", id))
	for id: String in Loadout.table("consumables"):
		if int(consumables.get(id, 0)) > 0:
			specs.append(_spec("consumables", id))
	var wanted := {}
	var plating := {}
	var bubble_colour := ""
	for spec in specs:
		for part: String in spec.get("parts", []):
			wanted[part] = true
		plating = spec.get("plating", plating)
		bubble_colour = spec.get("bubble", bubble_colour)
	_show_parts(wanted, animate)
	_show_bubble(bubble_colour, animate)
	_wear(plating, animate)


## The node showing `part`, or null.
func shown(part: String) -> Node3D:
	return _parts.get(part)


func part_names() -> Array:
	var names := _parts.keys()
	names.sort()
	return names


## The forcefield, or null.
func bubble() -> MeshInstance3D:
	return _bubble


func _process(delta: float) -> void:
	advance(delta)


## Moves the fades on by `delta` seconds (every frame; tests call it directly).
func advance(delta: float) -> void:
	for node: Node3D in _fading.keys():
		var k := minf(float(_fading[node]) + delta / FADE_S, 1.0)
		_set_alpha(node, k)
		if k >= 1.0:
			_fading.erase(node)
		else:
			_fading[node] = k
	if _blend_k < 1.0:
		_blend_k = minf(_blend_k + delta / FADE_S, 1.0)
		for mat: StandardMaterial3D in _blend:
			_tint(mat, (_blend[mat][0] as Color).lerp(_blend[mat][1], _blend_k))


static func _spec(table: String, id: String) -> Dictionary:
	return Loadout.table(table).get(id, {}).get("preview", {})


func _show_parts(wanted: Dictionary, animate: bool) -> void:
	for part: String in _parts.keys():
		if not wanted.has(part):
			_drop(_parts[part])
			_parts.erase(part)
	for part: String in wanted:
		if _parts.has(part):
			continue
		var node := RoverParts.build(part, get_parent() as Node3D)
		add_child(node)
		_parts[part] = node
		_appear(node, animate)


func _show_bubble(colour: String, animate: bool) -> void:
	if colour == "":
		if _bubble != null:
			_drop(_bubble)
			_bubble = null
		return
	if _bubble == null:
		var mat := ShaderMaterial.new()
		mat.shader = BUBBLE
		_bubble = ArtKit.part(ArtKit.sphere(BUBBLE_RADIUS, BUBBLE_RADIUS * 2.0, 48), mat, BUBBLE_AT)
		_bubble.name = "Forcefield"
		_bubble.scale = BUBBLE_SCALE
		_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bubble)
		_appear(_bubble, animate)
	(_bubble.material_override as ShaderMaterial).set_shader_parameter("tint", Color(colour))


func _appear(node: Node3D, animate: bool) -> void:
	_set_alpha(node, 0.0 if animate else 1.0)
	if animate:
		_fading[node] = 0.0


func _drop(node: Node3D) -> void:
	_fading.erase(node)
	remove_child(node)
	node.free()


func _set_alpha(node: Node3D, alpha: float) -> void:
	if node == _bubble:
		(_bubble.material_override as ShaderMaterial).set_shader_parameter("strength", alpha)
		return
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mesh.transparency = 1.0 - alpha


## Repaints the rover's light body, side panels and deck, or puts them back.
func _wear(plating: Dictionary, animate: bool) -> void:
	if plating == _plating:
		return
	var rover := get_parent()
	if _originals.is_empty():
		for child in rover.get_children():
			var mesh := child as MeshInstance3D
			if mesh != null and _shade_of(mesh.material_override) >= 0.0:
				_originals[mesh] = mesh.material_override
	var before := {}  # original material -> colour now showing
	for mesh: MeshInstance3D in _originals:
		before[_originals[mesh]] = (mesh.material_override as StandardMaterial3D).albedo_color
	_plating = plating.duplicate()
	_plated.clear()
	_blend.clear()
	_blend_k = 0.0 if animate and not plating.is_empty() else 1.0
	for mesh: MeshInstance3D in _originals:
		var original: StandardMaterial3D = _originals[mesh]
		if plating.is_empty():
			mesh.material_override = original
			continue
		if not _plated.has(original):
			var mat: StandardMaterial3D = original.duplicate()
			mat.metallic = float(plating.get("metallic", original.metallic))
			mat.roughness = float(plating.get("roughness", original.roughness))
			var target := Color(str(plating["color"]))
			var shade := _shade_of(original)
			target = target.darkened(shade - 1.0) if shade > 1.0 else target.lightened(1.0 - shade)
			_tint(mat, before[original] if _blend_k < 1.0 else target)
			if _blend_k < 1.0:
				_blend[mat] = [before[original], target]
			_plated[original] = mat
		mesh.material_override = _plated[original]


static func _tint(mat: StandardMaterial3D, colour: Color) -> void:
	mat.albedo_color = colour
	if mat.emission_enabled:
		mat.emission = colour


## Which plate a rover material is: 1 = body, above 1 = that much darker (side
## panels), below 1 = lighter (deck), -1 = not plating.
static func _shade_of(mat: Material) -> float:
	var m := mat as StandardMaterial3D
	if m == null:
		return -1.0
	if m.albedo_color == ROVER.BODY:
		return 1.0
	if m.albedo_color == ROVER.BODY_SHADE:
		return 1.15
	if m.albedo_color == ROVER.DECK:
		return 0.85
	return -1.0
