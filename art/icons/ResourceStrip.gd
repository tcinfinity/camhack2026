class_name ResourceStrip
extends GridContainer
## What is in store: an icon, name and amount per resource, on one line unless
## `columns` is lowered (the hub wraps it clear of the globe). Used by the hub
## and the loadout screen. Owner: D.

const ICON := 20

## The line as words ("Iron 31   Ice 0 …").
var text := ""
var _labels := {}  # resource id -> Label
var _color := HudStyle.TEXT


func _init(color := HudStyle.TEXT) -> void:
	_color = color
	columns = Economy.RESOURCES.size()
	add_theme_constant_override("h_separation", 20)
	add_theme_constant_override("v_separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_stock(stock: Dictionary) -> void:
	var words := PackedStringArray()
	for r: String in Economy.RESOURCES:
		if not _labels.has(r):
			_add(r)
		var line := "%s %d" % [Globe.RESOURCE_NAMES[r], int(stock.get(r, 0))]
		(_labels[r] as Label).text = line
		words.append(line)
	text = "   ".join(words)


func icons() -> Array[Node]:
	return find_children("*", "Control", true, false).filter(
			func(n: Node) -> bool: return n is ResourceIcon)


func _add(resource: String) -> void:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 7)
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pair.add_child(ResourceIcon.make(resource, ICON))
	var label := HudStyle.text("", 17, _color, "mono")
	pair.add_child(label)
	_labels[resource] = label
	add_child(pair)
