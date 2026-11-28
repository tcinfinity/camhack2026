extends Node
## Debug keys and the screenshot capture used to verify visuals.
## See docs/CONTRACTS.md §Debug.
##
## Capture: godot --path . <scene> -- --capture=out.png --capture-after=3.0
## saves the full window and quits. Needs a real renderer (not --headless).

signal skip_mission
signal ghost_toggled(on: bool)
signal spawn_falling_rock

const DOWNLINK_STEPS: Array[float] = [1.0, 0.5, 0.0]

var show_ghost := false
var _pinned_tier := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pinned_tier = int(GameState.arg_value("--camera-tier", "0"))
	var series := GameState.arg_value("--capture-times")
	if series != "":
		_capture_series(GameState.arg_value("--capture", "out/capture.png"), series)
		return
	var path := GameState.arg_value("--capture")
	if path != "":
		_capture_later(path, float(GameState.arg_value("--capture-after", "3.0")))


## --camera-tier=N pins the camera tier (captures and side-by-side checks);
## missions set their own tier on entering, so it is re-applied every frame.
func _process(_delta: float) -> void:
	if _pinned_tier > 0:
		GameState.camera_tier = _pinned_tier


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_F1:
			skip_mission.emit()
		KEY_F2:
			Link.nudge_delay(-0.5)  # keeps a running ramp going
		KEY_F3:
			Link.nudge_delay(0.5)
		KEY_F4:
			Link.blackout(Tuning.MINING_BLACKOUT_DURATION)
		KEY_F5:
			show_ghost = not show_ghost
			ghost_toggled.emit(show_ghost)
		KEY_F6:
			get_tree().call_group("feed_view", "force_glitch")
		KEY_F7:
			spawn_falling_rock.emit()
		KEY_F8:
			_cycle_camera_tier()
		KEY_F9:
			_cycle_downlink_scale()


## --capture=out/demo.png --capture-times=8.5,30,61 saves out/demo-008.5.png,
## out/demo-030.0.png ... from ONE run (seconds after start), then quits.
func _capture_series(path: String, times_csv: String) -> void:
	var times: Array[float] = []
	for t in times_csv.split(",", false):
		times.append(float(t))
	times.sort()
	var start := Time.get_ticks_msec() / 1000.0
	var stem := path.get_basename()
	var ok := true
	for t in times:
		var wait := t - (Time.get_ticks_msec() / 1000.0 - start)
		if wait > 0.0:
			await get_tree().create_timer(wait, true, false, true).timeout
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		ok = get_viewport().get_texture().get_image().save_png("%s-%05.1f.png" % [stem, t]) == OK and ok
	Audio.music("")
	await get_tree().create_timer(0.1).timeout
	get_tree().quit(0 if ok else 1)


func _capture_later(path: String, after: float) -> void:
	await get_tree().create_timer(after).timeout
	# force_draw, not `await frame_post_draw`: when the window is occluded or the
	# display is asleep Godot stops drawing and that signal never fires.
	# Twice, so the feed SubViewport and then the window are both current.
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	# A stream still playing at quit leaks; give the audio thread a few mixes
	# to drop it (one frame is not always enough).
	Audio.music("")
	await get_tree().create_timer(0.1).timeout
	get_tree().quit(0 if err == OK else 1)


## F8: camera tier Mk I -> II -> III -> IV -> I (CB-001 §1).
func _cycle_camera_tier() -> void:
	GameState.camera_tier = GameState.camera_tier % Tuning.CAMERA_TIERS.size() + 1
	var t: Dictionary = Tuning.CAMERA_TIERS[GameState.camera_tier - 1]
	HUD.notify("CAM %s" % t["name"], "info", 2.5, t["label"])


## F9: telemetry delay 1.0 -> 0.5 -> 0.0 (live video) of the command delay, to
## compare in play. Not saved; the next mission sets it from Tuning again.
func _cycle_downlink_scale() -> void:
	var i := DOWNLINK_STEPS.find(Link.downlink_scale)
	Link.downlink_scale = DOWNLINK_STEPS[(i + 1) % DOWNLINK_STEPS.size()]
	var what := "live video" if Link.downlink_scale == 0.0 else "telemetry %.0f%% of Δt" % (Link.downlink_scale * 100.0)
	HUD.notify("DOWNLINK ×%.1f" % Link.downlink_scale, "delay", 2.5, what)
