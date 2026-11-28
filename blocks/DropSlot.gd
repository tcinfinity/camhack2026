class_name DropSlot
extends Control
## The end of a block list. Dropping here appends to that list, which is how blocks get
## into an empty repeat / if body. Shows "drop blocks here" while its list is empty.

var editor: Node  # BlockEditor
var list_path: Array = []
var index := 0

var _hover := false
var _empty := false
var _font: Font = HudStyle.font("label")


func _init(owner_editor: Node, path: Array, list_size: int, empty_height := 26.0) -> void:
	editor = owner_editor
	list_path = path
	index = list_size
	_empty = list_size == 0
	custom_minimum_size.y = empty_height if _empty else 10.0
	mouse_filter = Control.MOUSE_FILTER_STOP


func _draw() -> void:
	var color := HudStyle.CYAN if _hover else Color(HudStyle.BORDER, 0.5)
	if _empty or _hover:
		_dashed_rect(Rect2(Vector2.ZERO, size).grow(-1.0), color)
	if _empty:
		var text := "drop blocks here"
		var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(_font, Vector2((size.x - w) * 0.5, size.y * 0.5 + 4.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HudStyle.TEXT_DIM if not _hover else HudStyle.CYAN)


func _dashed_rect(r: Rect2, color: Color) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], color, 1.0, 4.0)


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	var ok: bool = editor.accepts(data, list_path)
	_set_hover(ok)
	return ok


func _drop_data(_at: Vector2, data: Variant) -> void:
	_set_hover(false)
	editor.drop(data, list_path, index)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT or what == NOTIFICATION_DRAG_END:
		_set_hover(false)


func _set_hover(v: bool) -> void:
	if v != _hover:
		_hover = v
		queue_redraw()
