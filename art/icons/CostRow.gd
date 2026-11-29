class_name CostRow
extends HBoxContainer
## A price as number + resource icon, in Economy.RESOURCES order; or a word
## ("Free", "Owned") when there is nothing to pay. Short resources show red.

const ICON := 17

## The price in words: "Iron 30, Ice 10", "Free" or "Owned".
var text := ""
## Resources the store cannot cover.
var short: Array[String] = []

var _size := 17


func _init(font_size := 17) -> void:
	_size = font_size
	add_theme_constant_override("separation", 10)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_cost(cost: Dictionary, lacking: Array[String] = [], word := "Free") -> void:
	short = lacking
	for child in get_children():
		remove_child(child)
		child.free()
	var words := PackedStringArray()
	for r: String in Economy.RESOURCES:
		var n := int(cost.get(r, 0))
		if n <= 0:
			continue
		words.append("%s %d" % [Globe.RESOURCE_NAMES[r], n])
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 4)
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(HudStyle.label(str(n), _size, HudStyle.RED if r in lacking else HudStyle.TEXT, "mono_bold"))
		pair.add_child(ResourceIcon.make(r, ICON))
		add_child(pair)
	text = word if words.is_empty() else ", ".join(words)
	if words.is_empty():
		add_child(HudStyle.label(word, _size, HudStyle.GREEN, "medium"))
