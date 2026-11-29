class_name CutscenePlayer
extends CanvasLayer
## Plays one CutsceneScript over whatever is running (CB-003 §7.1). The game
## underneath pauses and its HUD hides; the scene is rendered through FeedView at
## the current camera tier. Space skips from the second viewing on (or in --demo),
## but not in the first SKIP_GRACE_S; the debug skip always works.
##
##   var p := CutscenePlayer.play("first_solkin")   # null if there is no file
##   await p.finished

signal finished(id: String)

const BARS := 74.0            # letterbox bar height, HUD space
const ANSWER_LETTER_S := 0.18
const CARD_FADE_S := 0.6
const SKIP_GRACE_S := 1.8     # a jump still being pressed is not a skip
const RadioSubtitleScript := preload("res://hud/RadioSubtitle.gd")
const BaseSet := preload("res://cutscenes/sets/BaseSet.gd")
const CaveSet := preload("res://cutscenes/sets/CaveSet.gd")
const HellSet := preload("res://cutscenes/sets/HellSet.gd")

var id := ""
var script_: CutsceneScript
var t := 0.0
var auto_step := true         # tests set false and call advance(dt)
var choice_made := -1

var _pulses: Array[PulseLine] = []
var _speakers: Array[String] = []   # actor id per pulse line
var _actors := {}                   # id -> Node3D
var _feed: FeedView
var _camera: Camera3D
var _subtitle: Label
var _decode_tag: Label
var _decoded: Label
var _replies: VBoxContainer
var _skip_hint: Label
var _card: Control            # the closing title card, if the script has one
var _radio: Control
var _cued := -1.0
var _glitch := {}             # the scripted glitch now on the feed
var _held := 0.0              # how long a choice has been waiting
var _seen := false
var _over := false
var _was_paused := false
var _hud_was_visible := false
var _hud_feed: Variant = null  # may be freed while we play


static func play(cutscene_id: String) -> CutscenePlayer:
	var s := CutsceneScript.load_id(cutscene_id)
	if s == null:
		return null
	var p := CutscenePlayer.new()
	p.setup(cutscene_id, s)
	(Engine.get_main_loop() as SceneTree).root.add_child(p)
	return p


func setup(cutscene_id: String, s: CutsceneScript) -> void:
	id = cutscene_id
	script_ = s
	name = "Cutscene_" + id
	layer = 20  # over the HUD (10), under the dev panel
	process_mode = Node.PROCESS_MODE_ALWAYS
	for line: Dictionary in s.data.get("pulses", []):
		_add_pulse(line.get("actor", ""), PulseLine.new(line.get("text", ""), float(line.get("t", 0.0)),
				float(line.get("letter_s", 0.2)), float(line.get("decode_lag", 1.0))))


func _ready() -> void:
	_seen = GameState.story.get("seen_cutscene_" + id, false)
	_was_paused = get_tree().paused
	_hud_was_visible = HUD.visible
	_hud_feed = HUD.get("_feed")
	get_tree().paused = true
	HUD.visible = false
	_build_world()
	_build_overlay()
	Debug.skip_mission.connect(skip)
	_apply()


func _process(delta: float) -> void:
	if auto_step:
		advance(delta)


## Moves the cutscene on by dt seconds.
func advance(dt: float) -> void:
	if _over or dt <= 0.0 or _menu_open():
		return
	if _waiting():
		_held += dt
		# Nobody at the keys (demo, autoplay): answer after a moment.
		if (GameState.demo_mode or GameState.has_arg("--autoplay")) \
				and _held >= float(_choice().get("auto_after", 4.0)):
			choose(0)
		else:
			_apply()
		return
	t += dt
	_radio._process(dt)  # on the cutscene's clock, so jumps and holds stay true
	if _choice_open() and t >= float(_choice()["t"]):
		t = float(_choice()["t"])
	for cue in script_.cues_between(_cued, t):
		if cue.has("line"):
			_radio.show_line(RadioLines.text(cue["line"]), float(cue.get("late", Tuning.FEED_DELAY)))
			if Audio.voice(RadioLines.text(cue["line"]), "control", "radio:" + str(cue["line"])) <= 0.0:
				Audio.sfx("packet")  # not recorded yet
		else:
			Audio.sfx(cue["sfx"])
	_cued = t
	_apply()
	if t >= script_.duration and not _waiting():
		_finish()


## Takes reply `index` of the cutscene's choice. False if none is being asked.
func choose(index: int) -> bool:
	var replies: Array = _choice().get("replies", [])
	if _over or not _waiting() or index < 0 or index >= replies.size():
		return false
	choice_made = index
	var reply: Dictionary = replies[index]
	GameState.solkin_trust += int(reply.get("trust", 0))
	GameState.story[_choice().get("flag", id + "_replied")] = true
	# The reply goes up with the delay; the answer comes back in light.
	var at := t + float(_choice().get("reply_delay", Link.delay))
	_add_pulse(_choice().get("actor", "solkin"),
			PulseLine.new(reply.get("answer", ""), at, ANSWER_LETTER_S, ANSWER_LETTER_S * 4.0))
	Audio.sfx("upload")
	_apply()
	return true


## The player's skip: refused on the first viewing unless the script says
## "skippable", and never in the first SKIP_GRACE_S.
func request_skip() -> bool:
	if not _may_skip() or t < SKIP_GRACE_S or _over or _menu_open():
		return false
	skip()
	return true


func _may_skip() -> bool:
	return _seen or GameState.demo_mode or bool(script_.data.get("skippable", false))


func skip() -> void:
	if not _over:
		Audio.stop_voice()
		_finish()


func _input(event: InputEvent) -> void:
	if _menu_open():
		return  # its keys are its own
	if event.is_action_pressed("primary"):
		request_skip()
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode in [KEY_1, KEY_2]:
		if choose(1 if key.keycode == KEY_2 else 0):
			get_viewport().set_input_as_handled()


func _finish() -> void:
	_over = true
	GameState.story["seen_cutscene_" + id] = true
	get_tree().paused = _was_paused
	HUD.visible = _hud_was_visible
	finished.emit(id)
	queue_free()


## The Esc settings menu over us.
func _menu_open() -> bool:
	var menu: SettingsMenu = get_tree().root.find_child("SettingsMenu", true, false)
	return menu != null and menu.is_open()


## Our feed leaving the tree clears the HUD's; give the mission's back.
func _exit_tree() -> void:
	if is_instance_valid(_hud_feed) and _hud_feed.is_inside_tree():
		HUD.set_feed.call_deferred(_hud_feed)


func _choice() -> Dictionary:
	return script_.data.get("choice", {})


## A choice that has not been answered, now or on an earlier viewing.
func _choice_open() -> bool:
	var c := _choice()
	return not c.is_empty() and choice_made < 0 \
			and not GameState.story.get(c.get("flag", id + "_replied"), false)


func _waiting() -> bool:
	return _choice_open() and t >= float(_choice()["t"])


func _add_pulse(actor: String, line: PulseLine) -> void:
	_speakers.append(actor)
	_pulses.append(line)


## Puts camera, actors and text where they belong at time t.
func _apply() -> void:
	var cam := script_.camera_at(t)
	_camera.position = cam["pos"]
	if not (cam["look"] as Vector3).is_equal_approx(cam["pos"]):
		_camera.look_at_from_position(cam["pos"], cam["look"])
	_camera.fov = cam["fov"]
	for actor_id: String in _actors:
		var node: Node3D = _actors[actor_id]
		var state := script_.actor_at(actor_id, t)
		node.visible = state["visible"]
		node.position = state["pos"]
		node.rotation.y = deg_to_rad(state["yaw"])
		if node is EchoActor:
			node.set_gesture(state["gesture"])
			node.set_flicker(t, state["flicker"])
		elif node is SolkinActor:
			var glow := 0.0
			for i in _pulses.size():
				if _speakers[i] == actor_id:
					glow = maxf(glow, _pulses[i].glow(t))
			node.set_glow(glow)
			node.set_gesture(state["gesture"])

	_apply_glitch()

	var sub := script_.subtitle_at(t)
	_subtitle.text = str(sub.get("text", ""))
	# The newest line Earth has started to decode.
	var line: PulseLine = null
	for p in _pulses:
		if p.decoded(t) != "" and (line == null or p.start > line.start):
			line = p
	_decoded.text = "" if line == null else line.decoded(t) + ("" if line.decoded(t) == line.text else " ▌")
	_decode_tag.visible = line != null
	if line != null:
		_decode_tag.text = "%s · LIGHT DECODED %.1fs LATE" % [Strings.FRIENDLY_MARTIANS.to_upper(), line.lag]
	_replies.visible = _waiting()
	_skip_hint.visible = _may_skip() and t >= SKIP_GRACE_S
	var card: Dictionary = script_.data.get("card", {})
	if _card != null:
		var since := t - float(card.get("t", 0.0))
		_card.visible = since >= 0.0
		_card.modulate.a = clampf(since / CARD_FADE_S, 0.05, 1.0)


## Link is paused, so the feed's own glitch timer never runs out: start and end
## each one here. suppress() ends a running glitch.
func _apply_glitch() -> void:
	var g := script_.glitch_at(t)
	if g == _glitch:
		return
	if not _glitch.is_empty():
		_feed.glitch.suppress(0.0)
	_glitch = g
	if not g.is_empty() and GameState.flag("glitches"):
		_feed.glitch.trigger(true, str(g.get("kind", "shift")))


func _build_world() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	match str(script_.data.get("set", "roadside")):
		"roadside":
			_feed.world.add_child(RoadsideSet.build())
		"ridge":
			_feed.world.add_child(RoadsideSet.ridge())
		"base":
			_feed.world.add_child(BaseSet.build())
		"cave":
			_feed.world.add_child(CaveSet.build())
		"hell":
			_feed.world.add_child(HellSet.build())
	_camera = Camera3D.new()
	_camera.current = true
	_camera.far = 600.0
	_feed.world.add_child(_camera)
	for a: Dictionary in script_.data.get("actors", []):
		var node: Node3D
		match str(a.get("kind", "")):
			"solkin":
				node = SolkinActor.new()
			"echo":
				node = EchoActor.new()
			"martian":
				node = MartianModel.make(str(a.get("model", "")),
						float(a.get("model_height", EchoActor.HEIGHT)), float(a.get("model_turn", 0.0)))
			"wreck":
				node = WreckActor.new(str(a.get("model", "")),
						float(a.get("model_height", EchoActor.HEIGHT)), float(a.get("model_turn", 0.0)))
			"rock":
				node = (load("res://art/rock.tscn") as PackedScene).instantiate()
			"rover":
				node = (load("res://art/rover.tscn") as PackedScene).instantiate()
			_:
				node = Node3D.new()
		node.scale = Vector3.ONE * float(a.get("scale", 1.0))
		_feed.world.add_child(node)
		_actors[a.get("id", "")] = node
	_feed.suppress_glitch(script_.duration + 60.0)  # Link is paused, so for all of it


func _build_overlay() -> void:
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	for top: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		if top:
			bar.offset_bottom = BARS
		else:
			bar.offset_top = -BARS
		ui.add_child(bar)
	_decode_tag = _line(ui, HudStyle.text("", HudStyle.LABEL, HudStyle.CYAN, "caps_bold"), 0.0, BARS + 34.0)
	_decode_tag.uppercase = false  # keeps the lower-case s in "1.2s"
	_decoded = _line(ui, HudStyle.text("", 46, HudStyle.CYAN, "title"), 0.0, BARS + 62.0)
	_subtitle = _line(ui, HudStyle.text("", 22, HudStyle.TEXT), 1.0, -BARS + 22.0)

	_replies = VBoxContainer.new()
	_replies.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_replies.offset_top = -BARS + 6.0  # in the bottom bar, clear of the picture
	var replies: Array = _choice().get("replies", [])
	for i in replies.size():
		var l := HudStyle.text("%d  ·  %s" % [i + 1, replies[i].get("text", "")], 20, HudStyle.AMBER, "medium")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_replies.add_child(l)
	ui.add_child(_replies)

	_radio = RadioSubtitleScript.new()
	var radio_area := Control.new()
	radio_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	radio_area.offset_bottom = -BARS + 24.0
	ui.add_child(radio_area)
	radio_area.add_child(_radio)
	_radio.set_process(false)

	_skip_hint = HudStyle.text("Space · skip", 15, HudStyle.TEXT_DIM, "caps")
	# Top right: the "Esc for settings" hint has the top left.
	_skip_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_skip_hint.offset_left = -HudStyle.INSET - 200.0
	_skip_hint.offset_right = -HudStyle.INSET
	_skip_hint.offset_top = 26.0
	_skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ui.add_child(_skip_hint)
	var card: Dictionary = script_.data.get("card", {})
	if not card.is_empty():
		_build_card(ui, card)
	HudStyle.ignore_mouse(ui)


## Black (or, with "dim" below 1, see-through) with the title in the middle and
## any "lines" under it.
func _build_card(ui: Control, card: Dictionary) -> void:
	_card = ColorRect.new()
	(_card as ColorRect).color = Color(0.0, 0.0, 0.0, float(card.get("dim", 1.0)))
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.visible = false
	ui.add_child(_card)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	_card.add_child(column)
	var texts: Array = [str(card.get("title", ""))] + card.get("lines", [])
	for i in texts.size():
		var label := HudStyle.text(str(texts[i]), 54, HudStyle.TEXT, "title") if i == 0 \
				else HudStyle.text(str(texts[i]), 22, HudStyle.TEXT_DIM, "medium")
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	if float(card.get("dim", 1.0)) < 1.0:
		# Seen through: the card has the words, so no second copy under it.
		_radio.get_parent().hide()
		ui.move_child(_skip_hint, -1)


## A centred full-width label `offset` px from the top (edge 0) or bottom (1).
func _line(parent: Control, label: Label, edge: float, offset: float) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.anchor_right = 1.0
	label.anchor_top = edge
	label.anchor_bottom = edge
	label.offset_top = offset
	label.offset_bottom = offset + 30.0
	parent.add_child(label)
	return label
