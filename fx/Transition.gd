class_name Transition
extends CanvasLayer
## The scene-change wipe (CB-005): diagonal strips brush in from the right with
## a glitch wash until the screen is black, the scene swaps under black, and the
## strips leave the same way. Main owns one and routes its changes through it.
##
##   transition.play(_go.bind("globe"))   # swap is called once, under black
##
## The mouse is held only on the way in; the new screen is live while it clears.

const COVER_S := 0.6
const REVEAL_S := 0.6
## A frame longer than this (a mission's _ready) does not eat the animation.
const MAX_STEP_S := 1.0 / 20.0
const SHADER := preload("res://fx/transition.gdshader")

## Swap at once and draw nothing: --autoplay / --soak (no added demo time) and
## headless runs.
var instant := false
## 0 clear .. 1 black (covering) .. 2 clear again (revealing).
var phase := 0.0
var _swap := Callable()
var _flash_t := -1.0  # a flash under way: seconds into it, else < 0
var _flash_s := 0.0
var _flash_peak := 0.0
var _pending := false
var _still := TextureRect.new()  # the last frame of a screen already gone
var _wipe := ColorRect.new()
var _material := ShaderMaterial.new()


func _init() -> void:
	name = "Transition"
	layer = 90  # over screens, cutscenes and HUD; under the dev panel and settings
	process_mode = Node.PROCESS_MODE_ALWAYS  # cutscenes pause the tree
	instant = DisplayServer.get_name() == "headless"
	_still.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_still)
	_material.shader = SHADER
	_wipe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wipe.material = _material
	add_child(_wipe)
	visible = false


func _ready() -> void:
	instant = instant or GameState.has_arg("--autoplay") or GameState.has_arg("--soak")


## Wipes to black, calls `swap`, wipes clear. A `still` is shown under the
## strips on the way in, for a screen that has already removed itself. Called
## again on the way in, the later swap replaces the earlier one.
func play(swap: Callable, still: Texture2D = null) -> void:
	_swap = swap
	if instant:
		_pending = true
		finish()
		return
	_flash_t = -1.0  # a flash under way becomes the wipe in
	if not _pending:
		# Cut short while clearing: come back in from about the same coverage.
		phase = clampf(2.0 - phase, 0.0, 1.0) if visible else 0.0
		_still.texture = still
		_still.visible = still != null
	_pending = true
	visible = true
	_apply()


## A brief glitch with no swap: the strips brush part-way in (`peak` of the way
## to black) and back out over `seconds`. Nothing in an instant transition.
func flash(seconds: float, peak: float) -> void:
	if instant or _pending:
		return
	_flash_t = 0.0
	_flash_s = maxf(seconds, 0.01)
	_flash_peak = clampf(peak, 0.0, 1.0)
	visible = true
	_apply()


## True until the swap has happened.
func is_covering() -> bool:
	return _pending


func blocks_mouse() -> bool:
	return visible and _wipe.mouse_filter == Control.MOUSE_FILTER_STOP


## Ends the wipe now, doing the swap first if it is still owed.
func finish() -> void:
	_do_swap()
	phase = 0.0
	visible = false


func advance(dt: float) -> void:
	if not visible:
		return
	if _flash_t >= 0.0 and not _pending:
		_flash_t += dt
		var x := _flash_t / _flash_s
		if x >= 1.0:
			_flash_t = -1.0
			finish()
			return
		phase = _flash_peak * sin(x * PI)
		_apply()
		return
	if _pending:
		phase = minf(phase + dt / COVER_S, 1.0)
		if phase >= 1.0:
			_do_swap()  # this frame is drawn black over the new scene
	else:
		phase += dt / REVEAL_S
		if phase >= 2.0:
			finish()
			return
	_apply()


func _process(delta: float) -> void:
	advance(minf(delta, MAX_STEP_S))


func _do_swap() -> void:
	if not _pending:
		return
	_pending = false  # first: the swap may start the next wipe
	_still.visible = false
	_still.texture = null
	_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swap.call()


func _apply() -> void:
	_wipe.mouse_filter = Control.MOUSE_FILTER_STOP if _pending else Control.MOUSE_FILTER_IGNORE
	_material.set_shader_parameter("phase", phase)
