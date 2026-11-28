class_name RunRoadStream
extends Node3D
## The Run's road and terrain, built in chunks so Run._ready does not freeze
## the game (#77). Every chunk starts at once on WorkerThreadPool; start() waits
## only for the chunks near the start (they run in parallel, so that is about
## one chunk's time) and the rest are added in _process as they finish.
## Chunks are cached (RunRoad), so restarts and later runs are instant.

var _level: RunLevel
var _pending: Array[Dictionary] = []   # {task, key, out: Array}


## Builds [from, to]; chunks overlapping [near_from, near_to] are ready on return.
func start(level: RunLevel, from: float, to: float, near_from: float, near_to: float) -> void:
	_level = level
	RunTerrain.warm_up()   # noise generators exist before any worker reads them
	var near: Array[Dictionary] = []
	var c0 := from
	while c0 < to:
		var c1 := minf(c0 + Tuning.RUN_ROAD_CHUNK_M, to)
		var mesh := RunRoad.cached(c0, c1, level)
		if mesh != null:
			add_child(RunRoad.instance(mesh))
		else:
			var job := {"key": RunRoad.key(c0, c1, level), "out": []}
			job["task"] = WorkerThreadPool.add_task(_compute.bind(job["out"], c0, c1, level))
			_pending.append(job)
			if c1 > near_from and c0 < near_to:
				near.append(job)
		c0 = c1
	for job in near:
		_finish(job)


func pending() -> int:
	return _pending.size()


func _process(_delta: float) -> void:
	for job in _pending.duplicate():
		if WorkerThreadPool.is_task_completed(job["task"]):
			_finish(job)


func _exit_tree() -> void:
	for job in _pending.duplicate():   # never leave a worker writing into a freed run
		_finish(job)


static func _compute(out: Array, c0: float, c1: float, level: RunLevel) -> void:
	out.append(RunRoad.arrays(c0, c1, level))


func _finish(job: Dictionary) -> void:
	if job not in _pending:
		return
	WorkerThreadPool.wait_for_task_completion(job["task"])
	_pending.erase(job)
	add_child(RunRoad.instance(RunRoad.commit(job["key"], job["out"][0])))
