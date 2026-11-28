class_name RunRoadStream
extends Node3D
## The Run's road and terrain, built in chunks so Run._ready does not freeze
## the game (#77). Every chunk starts at once on WorkerThreadPool; start() waits
## only for the chunks near the start (they run in parallel, so that is about
## one chunk's time) and the rest are added in _process as they finish.
## Chunks are cached (RunRoad), so restarts and later runs are instant. Endless
## runs add_range() as the road grows (uncached) and prune() what is behind.

var _pending: Array[Dictionary] = []   # {task, key, to, out: Array}


## Builds [from, to]; chunks overlapping [near_from, near_to] are ready on return.
func start(level: RunLevel, from: float, to: float, near_from: float, near_to: float,
		cache := true) -> void:
	RunTerrain.warm_up()   # noise generators exist before any worker reads them
	var near: Array[Dictionary] = []
	var c0 := from
	while c0 < to - 0.001:
		var c1 := minf(c0 + Tuning.RUN_ROAD_CHUNK_M, to)
		var job := add_range(level, c0, c1, cache)
		if not job.is_empty() and c1 > near_from and c0 < near_to:
			near.append(job)
		c0 = c1
	for job in near:
		_finish(job)


## One stretch of road. `level` must not change while it is built (pass a
## road_snapshot() if it is still growing). Returns the pending job, or {} if a
## cached mesh was used.
func add_range(level: RunLevel, from: float, to: float, cache := true) -> Dictionary:
	if cache and RunRoad.cached(from, to, level) != null:
		_add(RunRoad.cached(from, to, level), to)
		return {}
	var job := {"key": RunRoad.key(from, to, level) if cache else "", "to": to, "out": []}
	job["task"] = WorkerThreadPool.add_task(_compute.bind(job["out"], from, to, level))
	_pending.append(job)
	return job


## Frees road that ends before `before` metres (endless runs).
func prune(before: float) -> void:
	for child in get_children():
		if child.get_meta("to", INF) < before:
			child.queue_free()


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
	_add(RunRoad.commit(job["key"], job["out"][0]), job["to"])


func _add(mesh: ArrayMesh, to: float) -> void:
	var piece := RunRoad.instance(mesh)
	piece.set_meta("to", to)
	add_child(piece)
