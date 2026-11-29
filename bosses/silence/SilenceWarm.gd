extends Node3D
## Draws one of everything The Silence can throw, in front of the arena's camera,
## so their shaders are compiled before the fight is shown (as ChaseWarm does
## for the chase). Added while something covers the screen; remove() takes the
## samples away and hides again what was shown only to be drawn. Owner: final boss.

const View := preload("res://bosses/silence/SilenceView.gd")
const AHEAD_M := 16.0

var _view: View
var _arsenal: ArsenalView
var _hidden: Array[Node3D] = []   # the view's own, shown for the warm-up


## `at` is the drawn rover's distance.
func _init(view: View, arsenal: ArsenalView, at: float) -> void:
	name = "SilenceWarm"
	process_mode = Node.PROCESS_MODE_ALWAYS   # the particles must run to be drawn
	_view = view
	_arsenal = arsenal
	position = Vector3(0.0, 0.0, -(at + AHEAD_M))


func _ready() -> void:
	for piece: Node3D in _view.samples() + _arsenal.samples():
		add_child(piece)
		if piece.name == &"Flood":
			(piece as LavaSheet).pose(4.0, 1.0)
	ChaseBlast.spawn(self, Vector3(0.0, 0.0, 2.0)).set_progress(0.1)
	for hidden: Node3D in _view.hidden_parts():
		_hidden.append(hidden)
		hidden.visible = true


func remove() -> void:
	for node in _hidden:
		node.visible = false
	get_parent().remove_child(self)
	queue_free()
