class_name VolcanicRun
extends Node3D
## Everything a surface run needs on a volcanic site, in one node: the look,
## the scenery and the lava hazards, following the road as it grows.
##
## Run's hook: add it to the world, setup() it, then tick() each physics tick,
## update() each frame and count next_impact_in() with the other hazards.

const STRETCH_M := 120.0
const BEFORE_START_M := 60.0

var hazards: LavaHazards
var scenery: VolcanicScenery

var _level: RunLevel
var _events_seen := 0
var _scenery_to := -BEFORE_START_M


func setup(level: RunLevel, env: MarsEnvironment, road: Node3D, preset := "cinder") -> void:
	_level = level
	VolcanicLook.dress(env, preset)
	var ground := VolcanicLook.ground_material(preset)
	var paint := func(piece: Node) -> void:
		if piece is MeshInstance3D:
			piece.material_override = ground
	for piece in road.get_children():
		paint.call(piece)
	road.child_entered_tree.connect(paint)
	scenery = VolcanicScenery.new(preset,
		func(x: float, d: float) -> float: return RunTerrain.height(_level, x, d))
	add_child(scenery)
	hazards = LavaHazards.new()
	hazards.level = level
	hazards.crater = func(d: float) -> Vector3: return scenery.crater_ahead(d)
	add_child(hazards)
	_grow()


## Mars side, after the rover moved.
func tick(rover: RunRover) -> void:
	_grow()
	hazards.tick(rover)


## Earth side; `shown` is the displayed rover's distance.
func update(camera: Camera3D, shown: float) -> void:
	scenery.update(camera)
	scenery.prune(shown - Tuning.RUN_BEHIND_M)
	hazards.update_view(camera)
	hazards.prune(shown - Tuning.RUN_BEHIND_M)


func next_impact_in() -> float:
	return hazards.next_impact_in()


## Picks up what has been appended to the road since last time.
func _grow() -> void:
	if _level.events.size() > _events_seen:
		hazards.add_events(_level.events.slice(_events_seen))
		_events_seen = _level.events.size()
	while _scenery_to < _level.length:
		var to := minf(_scenery_to + STRETCH_M, _level.length)
		scenery.add_range(_scenery_to, to)
		_scenery_to = to
