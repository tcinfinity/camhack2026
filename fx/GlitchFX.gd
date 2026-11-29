class_name GlitchFX
extends Node
## Stream glitches on a FeedView (build prompt §3). Owner: A.
##
## Every GLITCH_INTERVAL_MIN..MAX seconds, for GLITCH_DURATION_MIN..MAX seconds,
## one of: a band of rows shifted sideways with a red/blue split, the feed
## frozen for 2-4 frames, or a band repeating the rows above it.
## Fairness: no glitch while suppressed (FeedView.suppress_glitch, called by a
## mission when a hazard is <= 1 s from the craft), during a warning banner's
## final second, during a blackout, or with GameState flag "glitches" off.

signal glitched(kind: String, frame: int)
## A freeze glitch let the picture move again (FeedView applies a held tier size).
signal unfrozen

const KINDS := ["shift", "freeze", "repeat"]
const TAG_HOLD_S := 1.2  # the HUD tag stays this long after the glitch

var rng := RandomNumberGenerator.new()
var active := ""            # kind running now, "" = none
var frame_id := 0           # the "FRAME #######" shown in the HUD tag
var tag_until := -1.0       # Link.now until which the HUD tag shows
## Multiplies how often glitches fire (camera tier glitch_rate; 1 = Mk I).
var rate := 1.0: set = set_rate
var _post: ShaderMaterial
var _world: SubViewport
var _next_at := 0.0
var _ends_at := 0.0
var _suppressed_until := -1.0
var _freeze_frames := 0
var _last_now := 0.0        # to notice Link.reset() putting the clock back


func setup(post: ShaderMaterial, world: SubViewport) -> void:
	_post = post
	_world = world
	rng.randomize()
	_schedule()


func _process(delta: float) -> void:
	advance(delta)


## Blocks new glitches for `seconds` and ends a running one at once, so no
## glitch overlaps the last second before a hazard reaches the craft.
func suppress(seconds: float) -> void:
	_suppressed_until = maxf(_suppressed_until, Link.now + seconds)
	if active != "":
		_stop()
		_schedule()


## Glitches now if fairness allows; `force` (debug F6) ignores the guards.
## `kind` "" picks one at random.
func trigger(force := false, kind := "") -> bool:
	if not force and not can_glitch():
		return false
	_start(kind if kind in KINDS else KINDS[rng.randi() % KINDS.size()])
	return true


func can_glitch() -> bool:
	if not GameState.flag("glitches") or Link.is_blackout():
		return false
	if Link.now < _suppressed_until:
		return false
	return not _banner_final_second()


func advance(_delta: float) -> void:
	# Every time here is a Link.now timestamp. A Link.reset() (checkpoint
	# restart, next Mining level) puts the clock back to 0 on the same FeedView:
	# end any glitch, drop the tag and suppression, and start a fresh interval.
	if Link.now < _last_now:
		_stop()
		tag_until = -1.0
		_suppressed_until = -1.0
		_schedule()
	_last_now = Link.now
	if active != "":
		if active == "freeze" and _freeze_frames > 0:
			_freeze_frames -= 1
			if _freeze_frames == 0 and not Link.is_blackout():
				_world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				unfrozen.emit()
		if Link.now >= _ends_at:
			_stop()
		return
	if Link.now >= _next_at:
		if not trigger():
			_next_at = Link.now + 0.5  # retry soon once it is fair again
		else:
			_schedule()


func _start(kind: String) -> void:
	_stop()
	active = kind
	_ends_at = Link.now + rng.randf_range(Tuning.GLITCH_DURATION_MIN, Tuning.GLITCH_DURATION_MAX)
	frame_id = rng.randi_range(1000, 9999999)
	tag_until = _ends_at + TAG_HOLD_S
	var y0 := rng.randf_range(0.1, 0.8)
	var band := Vector2(y0, y0 + rng.randf_range(0.04, 0.16))
	match kind:
		"shift":
			_post.set_shader_parameter("glitch_band", band)
			_post.set_shader_parameter("glitch_shift", rng.randf_range(-0.06, 0.06))
			# 1-3 Mk I pixels, so the split reads the same at every resolution.
			_post.set_shader_parameter("glitch_split", rng.randf_range(1.0, 3.0) * _world.size.x / 320.0)
		"repeat":
			_post.set_shader_parameter("glitch_band", band)
			_post.set_shader_parameter("glitch_repeat", 1.0)
		"freeze":
			_freeze_frames = rng.randi_range(2, 4)
			if not Link.is_blackout():
				_world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	glitched.emit(kind, frame_id)


func _stop() -> void:
	var was_frozen := active == "freeze" and _freeze_frames > 0 and not Link.is_blackout()
	if was_frozen:
		_world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_freeze_frames = 0
	active = ""
	_post.set_shader_parameter("glitch_band", Vector2(-1.0, -1.0))
	_post.set_shader_parameter("glitch_shift", 0.0)
	_post.set_shader_parameter("glitch_split", 0.0)
	_post.set_shader_parameter("glitch_repeat", 0.0)
	if was_frozen:
		unfrozen.emit()


func _schedule() -> void:
	var gap := rng.randf_range(Tuning.GLITCH_INTERVAL_MIN, Tuning.GLITCH_INTERVAL_MAX)
	_next_at = Link.now + gap / maxf(rate, 0.01)


func set_rate(v: float) -> void:
	var changed := not is_equal_approx(v, rate)
	rate = maxf(v, 0.0)
	if changed and active == "" and _world != null:
		_schedule()  # a new tier gets a fresh interval at its own rate


## Changes the rate keeping the current wait (scaled), so a rate swept every
## frame cannot postpone glitches for ever as a fresh interval would.
func retune(v: float) -> void:
	var new_rate := maxf(v, 0.01)
	_next_at = Link.now + maxf(_next_at - Link.now, 0.0) * maxf(rate, 0.01) / new_rate
	var keep := _next_at
	rate = new_rate
	_next_at = keep


## The HUD banner's last second: a glitch there could hide the countdown's end.
func _banner_final_second() -> bool:
	var b: Variant = HUD.get("_banner")
	if b == null or not b.is_active():
		return false
	return b.remaining >= 0.0 and b.remaining <= 1.0
