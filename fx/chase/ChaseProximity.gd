class_name ChaseProximity
extends Node
## The heartbeat as the pursuer closes (CB-004 §2): a red pulse at the edges of
## the feed that beats faster and stronger. Add it under feed.world, call
## set_closeness(0..1) every frame (0 = nothing behind), and for the sound:
## `pulse.beat.connect(func(c): sfx.play("heartbeat", 0.0, linear_to_db(0.4 + 0.6 * c)))`

signal beat(closeness: float)

const FAR_BEAT_S := 1.2
const NEAR_BEAT_S := 0.34
const DUB_AT_S := 0.17          # the second thump of each beat
const VIGNETTE := """
shader_type canvas_item;
uniform float strength = 0.0;
void fragment() {
	float edge = smoothstep(0.8, 1.4, length((UV - 0.5) * 2.0));
	COLOR = vec4(0.85, 0.06, 0.04, edge * strength);
}
"""

var closeness := 0.0
var _since := INF               # seconds since the last beat
var _mat := ShaderMaterial.new()


static func beat_interval(c: float) -> float:
	return lerpf(FAR_BEAT_S, NEAR_BEAT_S, clampf(c, 0.0, 1.0))


func _init() -> void:
	var shader := Shader.new()
	shader.code = VIGNETTE
	_mat.shader = shader
	var layer := CanvasLayer.new()
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _mat
	layer.add_child(rect)


func set_closeness(c: float) -> void:
	closeness = clampf(c, 0.0, 1.0)


func advance(delta: float) -> void:
	if closeness <= 0.0 or Link.is_blackout():
		_since = INF
		_mat.set_shader_parameter("strength", 0.0)
		return
	_since += delta
	if _since >= beat_interval(closeness):
		_since = 0.0
		beat.emit(closeness)
	var thump := maxf(1.0 - _since / 0.16, 0.0)
	if _since >= DUB_AT_S:
		thump = maxf(thump, 0.7 * (1.0 - (_since - DUB_AT_S) / 0.18))
	_mat.set_shader_parameter("strength", thump * lerpf(0.25, 0.6, closeness))


func _process(delta: float) -> void:
	advance(delta)
