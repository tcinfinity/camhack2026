extends Node
## Does the chase's slow first-time work while the results screen is up (#215
## 5): the road and the sounds on a worker thread, and one of the Echo and of
## each effect drawn off screen, so their shaders are compiled before the chase.
## Main adds one ahead of the chase; Chase calls finish().

const PURSUER := preload("res://art/enemies/pursuer.tscn")
const EchoLook := preload("res://missions/chase/EchoLook.gd")
const StrikeColumn := preload("res://missions/chase/ChaseStrikeColumn.gd")
const DRAWN_FRAMES := 10       # then the off-screen scene is thrown away

static var _task := -1

var _view := SubViewport.new()
var _frames := 0


## Waits for the worker, if one is still busy.
static func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _ready() -> void:
	name = "ChaseWarm"
	process_mode = Node.PROCESS_MODE_ALWAYS
	finish()
	RunTerrain.warm_up()   # on this thread, before the worker reads the noise
	_task = WorkerThreadPool.add_task(_build)
	_draw_once()


func _exit_tree() -> void:
	finish()


func _process(_delta: float) -> void:
	_frames += 1
	if _frames > DRAWN_FRAMES:
		_view.queue_free()
		set_process(false)


static func _build() -> void:
	ChaseArena.prepare()
	for id: String in ChaseSfx.IDS:
		ChaseSfx.stream(id)


func _draw_once() -> void:
	_view.size = Vector2i(64, 36)
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var camera := Camera3D.new()
	_view.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 5.0, 12.0), Vector3.ZERO)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	_view.add_child(sun)
	var echo := PURSUER.instantiate()
	_view.add_child(echo)
	EchoLook.real(echo)
	var fake := PURSUER.instantiate()
	_view.add_child(fake)
	EchoLook.copy(fake, 3)
	StrikeColumn.spawn(_view, Vector3.ZERO).set_progress(0.1)
	_view.add_child(ChaseStrikeMarker.new(Tuning.RUN_LANE_WIDTH, Tuning.CHASE_BLAST_HALF_M * 2.0))
	# Posed part-way through, so they hold still and every part is visible.
	ChaseBlast.spawn(_view, Vector3.ZERO).set_progress(0.1)
	ChaseHit.spawn(_view, Vector3.ZERO, true).set_progress(0.1)
