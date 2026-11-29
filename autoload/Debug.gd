extends Node
## Debug keys and the screenshot capture used to verify visuals.
## See docs/CONTRACTS.md §Debug.
##
## Capture: godot --path . <scene> -- --capture=out.png --capture-after=3.0
## saves the full window and quits. Needs a real renderer (not --headless).

signal skip_mission
signal ghost_toggled(on: bool)
signal spawn_falling_rock

const FEED_STEPS: Array[float] = [0.0, 0.5, 2.0]  # Tuning.FEED_DELAY, seconds

var show_ghost := false
const DEV_STEP := 0.1
var _panel: DevPanel
var _pinned_tier := 0


func _ready() -> void:
	_panel = DevPanel.new()
	_panel.name = "DevPanel"
	add_child(_panel)
	_panel.visible = GameState.has_arg("--dev-panel")  # captures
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


## Keys that work without the Fn row. Handled in _input, before any GUI, so a
## focused block-editor button never sees Shift+Enter, and the minus / equals
## keys (not used by the game or the editor) never reach it either.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code == KEY_QUOTELEFT or code == KEY_SECTION or key.keycode == KEY_QUOTELEFT or key.keycode == KEY_SECTION:
		_panel.toggle()
	elif code == KEY_MINUS or code == KEY_KP_SUBTRACT:
		nudge_dev_scale(-DEV_STEP)
	elif code == KEY_EQUAL or code == KEY_KP_ADD:
		nudge_dev_scale(DEV_STEP)
	elif (code == KEY_ENTER or code == KEY_KP_ENTER) and key.shift_pressed:
		skip()
	else:
		return
	get_viewport().set_input_as_handled()


## Lowers or raises Link.dev_scale (the delay multiplier) and says so on the HUD.
func nudge_dev_scale(d: float) -> void:
	Link.dev_scale = clampf(snappedf(Link.dev_scale + d, 0.01), DevPanel.DEV_MIN, DevPanel.DEV_MAX)
	HUD.notify("DELAY ×%.1f" % Link.dev_scale, "delay", 2.0, "%.1f s one-way now" % Link.delay)


## F1, Shift+Enter, SKIP MISSION: Main skips the current mission or screen.
func skip() -> void:
	skip_mission.emit()


## REFILL HULL: the running mission's TRUE craft back to full hull (it reaches
## the screen through telemetry, like everything else).
func refill_hull() -> void:
	GameState.hull = Tuning.HULL_MAX
	for m in get_tree().root.find_children("*", "Mission", true, false):
		var craft: Variant = null
		if m.has_method("true_rover"):
			craft = m.true_rover()       # Run
		elif m.has_method("world"):
			craft = m.world()            # Mining
		else:
			craft = m.get("_rocket")     # Launch has no public accessor yet
		if craft != null and "hull" in craft:
			craft.hull = Tuning.HULL_MAX
	HUD.notify("HULL REFILLED", "powerup", 2.0)


## "mining", "card:after_run", ... for the panel's status line.
func current_step_name() -> String:
	var main := get_tree().current_scene
	if main != null and "step" in main and str(main.step) != "":
		return str(main.step)
	for m in get_tree().root.find_children("*", "Mission", true, false):
		return m.scene_file_path.get_file().get_basename().to_lower()
	return main.name if main != null else "?"


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_F1:
			skip()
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
			_cycle_feed_delay()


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
	Audio.music("", 0.0)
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
	Audio.music("", 0.0)
	await get_tree().create_timer(0.1).timeout
	get_tree().quit(0 if err == OK else 1)


## F8: camera tier Mk I -> II -> III -> IV -> I (CB-001 §1).
func _cycle_camera_tier() -> void:
	GameState.camera_tier = GameState.camera_tier % Tuning.CAMERA_TIERS.size() + 1
	var t: Dictionary = Tuning.CAMERA_TIERS[GameState.camera_tier - 1]
	HUD.notify("CAM %s" % t["name"], "info", 2.5, t["label"])


## F9: telemetry delay 1.0 -> 0.5 -> 0.0 (live video) of the command delay, to
## compare in play. Not saved; the next mission sets it from Tuning again.
func _cycle_feed_delay() -> void:
	var i := FEED_STEPS.find(Tuning.FEED_DELAY)
	Tuning.FEED_DELAY = FEED_STEPS[(i + 1) % FEED_STEPS.size()]
	var what := "live video" if Tuning.FEED_DELAY == 0.0 else "the picture is %.1f s old" % Tuning.FEED_DELAY
	HUD.notify("FEED DELAY %.1f S" % Tuning.FEED_DELAY, "delay", 2.5, what)