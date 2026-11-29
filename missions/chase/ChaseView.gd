extends Node3D
## Draws the chase as Earth sees it: road, hazards, the rover, the Echo and its
## copies, plus fx/chase's blast, hit, shake, heartbeat and sounds. The strike
## marker and missile are ChaseStrikeView; the rules are ChaseRules.

const ROVER := preload("res://art/rover.tscn")
const HAZARDS := {"rock": preload("res://art/rock.tscn"), "crack": preload("res://art/lava_crack.tscn")}
const EchoLook := preload("res://missions/chase/EchoLook.gd")
const StrikeColumn := preload("res://missions/chase/ChaseStrikeColumn.gd")
const PURSUER := preload("res://art/enemies/pursuer.tscn")
const CAM_HEIGHT := 7.5        # high and back far enough that the Echo is in shot
const CAM_BACK := 21.0
const CAM_LOOK_AHEAD := 2.0
const CHANGE_LANE_MPS := 9.0
const COLUMN_CARRY := 0.85     # a strike's dust trails the chase this much of its pace
## The Echo's bracket: chest high and shallow, so it ends at its feet and stays
## clear of Houston's subtitle.
const ECHO_BOX := Vector3(1.6, 2.2, 0.4)
const CHEST_M := 1.2
const FAR_HEARTBEAT := 0.25    # closeness at the usual gap; 1 when it rams
const HIT_SHAKE := 0.5         # a rock, crack or ram

var rover: Node3D
var pursuer: Node3D
var echo_mark := Node3D.new()  # what the HUD brackets
var feed: FeedView
var sfx: ChaseSfx              # null while capturing
var level := RunLevel.endless("chase")

var _camera := Camera3D.new()
var _guides := RunLaneGuides.new()
var _markers := RunMarkers.new()
var _scenery := ChaseScenery.new()
var _columns: Array[Node3D] = []   # strike dust still in the air
var _dust: RunDust
var _fakes: Array[Node3D] = []
var _pulse := ChaseProximity.new()
var _shake := ChaseShake.new()
var _echo_track := -1
var _items: Array[Node3D] = []   # the hazards on the road
var _off := -1.0                 # seconds into the drive-off; < 0 before it
var _off_from := Vector3.ZERO
var _off_speed := 0.0
var _off_s := Tuning.CHASE_OFF_S


func build(hazards: Array[Dictionary]) -> void:
	level.append_chunk({"slope": 0.0, "length": ChaseArena.loop_length() * Tuning.CHASE_TRACK_LOOPS})
	_camera.fov = Tuning.RUN_CAM_FOV
	_camera.far = 1500.0
	add_child(_camera)
	_camera.current = true
	add_child(_scenery)
	_scenery.setup(_camera)
	# The ridge is the cliffhanger's: from this high camera it hangs over the road.
	_scenery.ridge.visible = false
	_guides.level = level
	add_child(_guides)
	_markers.level = level
	add_child(_markers)
	_dust = RunDust.new()
	add_child(_dust)
	add_hazards(hazards)
	rover = ROVER.instantiate()
	add_child(rover)
	pursuer = _make_pursuer()
	add_child(pursuer)
	EchoLook.real(pursuer)
	echo_mark.position.y = CHEST_M
	pursuer.add_child(echo_mark)
	_echo_track = HUD.track(echo_mark, "hazard", "ECHO", {"size": ECHO_BOX})
	_add_effects()
	for i in Tuning.RUN_LANES - 1:
		var fake := _make_pursuer()
		fake.visible = false
		add_child(fake)
		_fakes.append(fake)


func add_hazards(hazards: Array[Dictionary]) -> void:
	for h in hazards:
		var item: Node3D = HAZARDS[h["type"]].instantiate()
		item.position = on_road(int(h["lane"]), float(h["at"]))
		add_child(item)
		_items.append(item)


## Takes away every hazard beyond road distance `from_m`.
func clear_road(from_m: float) -> void:
	for item: Node3D in _items.filter(func(n: Node3D) -> bool: return -n.position.z > from_m):
		_items.erase(item)
		item.queue_free()


## The rover zooms off up the road and into the haze; the camera stays put.
func drive_off(speed_mps: float, seconds: float) -> void:
	_off = 0.0
	_off_s = seconds
	_off_from = rover.position
	_off_speed = speed_mps
	_guides.visible = false
	_markers.visible = false


## `shown` is the telemetry on screen.
func update(shown: Dictionary, delta: float) -> void:
	var pos: Vector3 = shown["position"]
	var driving_off := _off >= 0.0
	# Once it drives off, the road and the camera stay where they were.
	var d := -_off_from.z if driving_off else -pos.z
	if driving_off:
		_advance_off(delta)
	else:
		rover.position = pos + Vector3(0.0, RunTerrain.bump(pos.x, d), 0.0)
	var down: bool = shown["outcome"] == "destroyed"
	pursuer.rotation.z = 1.4 if down else 0.0
	if not driving_off:
		var was := _camera.position.z
		_aim_camera(pos.x, d, shown, delta)
		_carry_columns((_camera.position.z - was) * COLUMN_CARRY)
	var echo_at := _echo_m(shown)
	if down and echo_tracked():   # the wreck drops out of shot, past the subtitle
		HUD.untrack(_echo_track)
		_echo_track = -1
	var closing := inverse_lerp(Tuning.CHASE_GAP_M, Tuning.CHASE_RAM_GAP_M, float(shown["gap"]))
	_pulse.set_closeness(0.0 if shown["outcome"] != "" else lerpf(FAR_HEARTBEAT, 1.0, clampf(closing, 0.0, 1.0)))
	_place_echo(pursuer, float(shown["pursuer_x"]), echo_at, delta)
	_gait(pursuer, "idle" if down else _echo_gait(shown), _echo_speed(shown))
	var lanes: Array = shown["fakes"]
	for i in _fakes.size():
		var fake := _fakes[i]
		var appearing := not fake.visible
		fake.visible = i < lanes.size()
		if fake.visible:
			var x := RunRover.lane_x(int(lanes[i]))
			if appearing:
				fake.position.x = x
			_place_echo(fake, x, echo_at, delta)
			_gait(fake, _echo_gait(shown), _echo_speed(shown))
			EchoLook.copy(fake, GameState.camera_tier)
	if not driving_off:
		_guides.update(d)
		_markers.update(shown)
	_scenery.follow(d)
	_dust.follow(rover.position, float(shown["speed"]), not driving_off and pos.y > 0.15)
	_shake.apply(_camera, delta, feed == null or feed.glitch.can_glitch())


func _carry_columns(dz: float) -> void:
	for i in range(_columns.size() - 1, -1, -1):
		if is_instance_valid(_columns[i]):
			_columns[i].position.z += dz
		else:
			_columns.remove_at(i)


## Eased: from the speed it had, ever faster.
func _advance_off(delta: float) -> void:
	_off = minf(_off + delta, _off_s)
	var p := _off / _off_s
	var gone := _off_speed * _off + (Tuning.CHASE_OFF_M - _off_speed * _off_s) * p * p * p
	var d := -_off_from.z + gone
	var x := _off_from.x
	rover.position = Vector3(x, move_toward(rover.position.y, RunTerrain.bump(x, d), delta * 4.0), -d)


## Road distance of the Echo on screen.
func _echo_m(shown: Dictionary) -> float:
	return -(shown["position"] as Vector3).z - float(shown["gap"])


func _echo_gait(_shown: Dictionary) -> String:
	return "run"


func _aim_camera(rover_x: float, d: float, _shown: Dictionary, _delta: float) -> void:
	var cam_x := rover_x * Tuning.RUN_CAM_LANE_FOLLOW
	_camera.position = Vector3(cam_x, CAM_HEIGHT, -d + CAM_BACK)
	_camera.look_at(Vector3(cam_x, 0.0, -d - CAM_LOOK_AHEAD))


## The Echo's ground speed (m/s): the rover's, plus what it is gaining. Its feet
## are matched to this.
func _echo_speed(shown: Dictionary) -> float:
	return maxf(float(shown["speed"]) + float(shown["closing"]), 0.0)


## How an Echo moves: "idle" | "walk" | "run", at `speed_mps` over the ground.
func _gait(echo: Node3D, gait: String, speed_mps: float) -> void:
	(echo as Pursuer).play(gait)
	(echo as Pursuer).set_speed(speed_mps)


func echo_tracked() -> bool:
	return _echo_track >= 0


## Every frame a missile is in the air: its whistle peaks as the feed shows it land.
func incoming(shot_id: int, seconds_left: float) -> void:
	if sfx != null:
		sfx.incoming(shot_id, seconds_left)


## The interceptor lands on `lane` at `at`; `hit` and `destroyed` say what it did
## to the Echo.
func strike_landed(lane: int, at: float, hit: bool, destroyed: bool) -> void:
	var blast := ChaseBlast.spawn(feed.world, on_road(lane, at), feed.glitch)
	blast.shake.connect(_shake.add)
	_columns.append(StrikeColumn.spawn(feed.world, on_road(lane, at), feed.glitch))
	_play("blast")
	if hit:
		var struck := ChaseHit.spawn(feed.world, pursuer.position, destroyed, feed.glitch)
		struck.shake.connect(_shake.add)
		_play("destroyed" if destroyed else "hit")


func jolt() -> void:
	_shake.add(HIT_SHAKE)


func _add_effects() -> void:
	add_child(_pulse)
	# Silent while capturing: a sound still playing at quit leaks.
	if GameState.arg_value("--capture") == "":
		sfx = ChaseSfx.new()
		add_child(sfx)
	_pulse.beat.connect(func(c: float) -> void: _play("heartbeat", linear_to_db(0.4 + 0.6 * c)))


func _play(id: String, volume_db := 0.0) -> void:
	if sfx != null:
		sfx.play(id, 0.0, volume_db)


func on_road(lane: int, distance: float) -> Vector3:
	var x := RunRover.lane_x(lane)
	return Vector3(x, ChaseArena.height(x, distance), -distance)


func _place_echo(echo: Node3D, x: float, d: float, delta: float) -> void:
	echo.position = Vector3(move_toward(echo.position.x, x, delta * CHANGE_LANE_MPS), 0.0, -d)


func _make_pursuer() -> Node3D:
	return PURSUER.instantiate()
