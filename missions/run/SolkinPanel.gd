class_name SolkinPanel
extends PanelContainer
## Crisp message card for the Solkin encounter, bottom right above the radio
## line: an amber "received late" header, the message typing out, and two
## reply options (cyan: they go up the link).

const WIDTH := 440.0

var _header: Label
var _message: Label
var _options: Array[Label] = []
var _replies: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", HudStyle.panel())
	custom_minimum_size = Vector2(WIDTH, 0.0)
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -HudStyle.INSET
	offset_bottom = -96.0   # between the status panel and the radio line
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_header = HudStyle.label("", 13, HudStyle.AMBER, "caps")
	box.add_child(_header)
	_message = HudStyle.label("", 18, HudStyle.TEXT)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(WIDTH - 28.0, 52.0)
	box.add_child(_message)
	for i in 2:
		var option := HudStyle.label("", 16, HudStyle.CYAN)
		option.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		option.custom_minimum_size = Vector2(WIDTH - 28.0, 0.0)
		box.add_child(option)
		_options.append(option)
	var hint := HudStyle.label("1 / 2 to reply before the message ends", 12, HudStyle.TEXT_DIM, "mono")
	box.add_child(hint)


func open(replies: Array, lateness: float) -> void:
	_replies = replies
	_header.text = "%s · RECEIVED +%.1f s" % [Strings.FRIENDLY_MARTIANS.to_upper(), lateness]
	_message.text = ""
	for i in _options.size():
		_options[i].text = "[%d]  %s" % [i + 1, _reply_text(i)]
		_options[i].modulate = Color.WHITE
	visible = true


func show_text(text: String) -> void:
	_message.text = text


## Highlights the chosen reply and dims the other.
func mark(index: int) -> void:
	for i in _options.size():
		if i == index:
			_options[i].text = "[%d]  %s  · SENT" % [i + 1, _reply_text(i)]
		else:
			_options[i].modulate = Color(1, 1, 1, 0.35)


func _reply_text(i: int) -> String:
	return str(_replies[i].get("text", "")) if i < _replies.size() else ""
