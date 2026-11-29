class_name BlockPalette
extends GridContainer
## The palette of blocks. Drag a chip into the program (or click it to append); drag a
## program block back here to delete it.

const OPS: Array[String] = [
	"forward", "turn_left", "turn_right", "drill", "wait", "move_to_safe_tile",
	"repeat", "repeat_until", "if",
]

## Deep digs (CONTRACTS §13). "brace" joins with the brace upgrade (CB2-12).
const DIG_OPS: Array[String] = [
	"forward", "turn_up", "turn_down", "turn_left", "turn_right", "return_to_shaft",
	"drill", "extract", "use", "repeat", "repeat_until", "if", "wait",
]

## Layered digs (CB-005): flat moves, and the shaft is the only way up or down.
const LAYER_OPS: Array[String] = [
	"forward", "turn_left", "turn_right", "go_to_shaft", "lift_to", "drill", "extract",
	"use", "repeat", "repeat_until", "if", "wait",
]

var editor: Node  # BlockEditor
var ops: Array[String] = OPS

var _hover := false


func _init(owner_editor: Node, block_ops: Array[String] = OPS) -> void:
	editor = owner_editor
	ops = block_ops
	columns = 5 if ops == DIG_OPS or ops == LAYER_OPS else 3  # the dig editor is wider (HUD_DIG_EDITOR_WIDTH)
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for op in ops:
		add_child(Chip.new(self, op))


func _draw() -> void:
	if _hover:
		draw_rect(Rect2(Vector2.ZERO, size).grow(3.0), HudStyle.RED, false, 1.0)


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	var ok: bool = data is Dictionary and data.get("kind", "") == "move"
	_set_hover(ok)
	return ok


func _drop_data(_at: Vector2, data: Variant) -> void:
	_set_hover(false)
	editor.delete_block(data["path"])


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT or what == NOTIFICATION_DRAG_END:
		_set_hover(false)


func _set_hover(v: bool) -> void:
	if v != _hover:
		_hover = v
		queue_redraw()


class Chip:
	extends PanelContainer

	var palette: BlockPalette
	var op := ""

	func _init(owner_palette: BlockPalette, block_op: String) -> void:
		palette = owner_palette
		op = block_op
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_DRAG
		tooltip_text = "Drag into the program, or click to add at the end"
		var sb := HudStyle.panel(HudStyle.BORDER, Color(HudStyle.PANEL_BG, 0.5), 5.0)
		sb.content_margin_left = 8
		add_theme_stylebox_override("panel", sb)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)
		row.add_child(BlockGlyph.make(op, 14.0))
		row.add_child(HudStyle.label(BlockRow.NAMES[op], 12, HudStyle.TEXT, "bold"))

	func _get_drag_data(_at: Vector2) -> Variant:
		if get_viewport().gui_is_dragging():
			set_drag_preview(BlockEditor.drag_preview(op))
		return {"kind": "new", "op": op}

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed \
				and not get_viewport().gui_is_dragging():
			palette.editor.drop({"kind": "new", "op": op}, [], palette.editor.program.size())

	# Drops over a chip count as drops on the palette.
	func _can_drop_data(at: Vector2, data: Variant) -> bool:
		return palette._can_drop_data(at, data)

	func _drop_data(at: Vector2, data: Variant) -> void:
		palette._drop_data(at, data)
