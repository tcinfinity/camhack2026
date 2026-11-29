extends Control
## Opening: plays res://video/intro.ogv if it exists, otherwise a title card.
## SPACE skips. Emits `finished`. Owner: A.

signal finished

const VIDEO := "res://video/intro.ogv"

var _t := 0.0
var _length := 0.0
var _done := false
var _player: VideoStreamPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if ResourceLoader.exists(VIDEO):
		_player = VideoStreamPlayer.new()
		_player.stream = load(VIDEO)
		_player.expand = true
		_player.set_anchors_preset(Control.PRESET_FULL_RECT)
		_player.finished.connect(_finish)
		add_child(_player)
		_player.play()
		return
	var line := StoryText.text("titles", "intro")
	# long enough for the narrator to finish the line
	_length = maxf(Tuning.pick(Tuning.INTRO_CARD_S, Tuning.INTRO_CARD_DEMO_S),
			Audio.voice(line, "narrator", "title:intro") + 0.3)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	add_child(box)
	for row: Array in [["MARS · SOL 1", 13, HudStyle.AMBER, "caps"],
			[line, 26, HudStyle.TEXT, "label"],
			["One-way light time: rising", 15, HudStyle.TEXT_DIM, "mono"]]:
		var l := HudStyle.label(row[0], row[1], row[2], row[3])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
	modulate.a = 0.0


func _process(delta: float) -> void:
	if _player != null:
		return
	_t += delta
	modulate.a = clampf(minf(_t / 0.5, (_length - _t) / 0.5), 0.0, 1.0)
	if _t >= _length:
		_finish()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
