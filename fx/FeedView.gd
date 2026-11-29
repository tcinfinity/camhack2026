class_name FeedView
extends Control
## The PS1 feed: a 320x180 SubViewport shown full-screen with nearest filtering
## and the post shader. See docs/CONTRACTS.md §FeedView. Owner: A.
##
## Usage (missions):
##   var feed := FeedView.new()
##   add_child(feed)
##   feed.world.add_child(my_3d_root)   # must contain a current Camera3D

const POST_SHADER := preload("res://fx/ps1_post.gdshader")
## Bars around the feed on windows that are not 16:9 (the HUD panel colour, opaque).
const BAR_COLOR := Color(6 / 255.0, 10 / 255.0, 18 / 255.0, 1.0)
## Every feed is in this group (GraphicsSettings re-applies the resolution scale).
const GROUP := "feed_view"

## Add the mission's 3D scene (with its Camera3D) under this viewport.
var world: SubViewport
var _rect: TextureRect
var _post: ShaderMaterial
## Stream glitches; the HUD reads its tag fields.
var glitch: GlitchFX
## Camera tier this feed is showing (1-4). Set through apply_tier().
var tier := 1
## The set_quality() value (0-1), or -1 while the picture follows the tier.
var quality := -1.0
## HUD camera tag text while a quality is set, e.g. "NATIVE · HDR".
var quality_label := ""
var _pending_size := Vector2i.ZERO  # a tier's render size waiting for the picture to move


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	world = SubViewport.new()
	world.name = "World"
	world.size = Tuning.FEED_SIZE
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	world.msaa_3d = Viewport.MSAA_DISABLED
	add_child(world)
	var bars := ColorRect.new()
	bars.name = "Bars"
	bars.color = BAR_COLOR
	bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bars)
	_rect = TextureRect.new()
	_rect.name = "Screen"
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.texture = world.get_texture()
	_post = ShaderMaterial.new()
	_post.shader = POST_SHADER
	_rect.material = _post
	add_child(_rect)
	glitch = GlitchFX.new()
	glitch.name = "GlitchFX"
	glitch.setup(_post, world)
	glitch.unfrozen.connect(_apply_pending_size)
	add_child(glitch)
	resized.connect(_fit)


## The feed keeps 16:9 with square pixels: the largest 16:9 rect centred in
## this control, with bars (letterbox or pillarbox) around it. On a 16:9
## window it fills the control exactly, as before.
func _feed_rect() -> Rect2:
	var aspect := float(Tuning.FEED_SIZE.x) / Tuning.FEED_SIZE.y
	var w := minf(size.x, size.y * aspect)
	var h := w / aspect
	return Rect2(((size - Vector2(w, h)) * 0.5).round(), Vector2(w, h).round())


func _fit() -> void:
	var r := _feed_rect()
	_rect.position = r.position
	_rect.size = r.size
	# Native tiers follow the window size.
	if not is_inside_tree():
		return
	if quality >= 0.0:
		set_quality(quality)
	elif Tuning.CAMERA_TIERS[GraphicsSettings.look_tier(tier) - 1].get("size", Tuning.FEED_SIZE) == Vector2i.ZERO:
		_set_render_size(_tier_size(Tuning.CAMERA_TIERS[GraphicsSettings.look_tier(tier) - 1]))


## Resizes the render target, unless the picture is frozen (loss of signal or a
## freeze glitch): reallocating then would throw away the frozen frame, so the
## size waits in _pending_size until the picture moves again. The shader's
## feed_size always matches the texture actually shown.
func _set_render_size(s: Vector2i) -> void:
	if _picture_frozen():
		_pending_size = s if s != world.size else Vector2i.ZERO
		return
	_pending_size = Vector2i.ZERO
	world.size = s
	_post.set_shader_parameter("feed_size", Vector2(world.size))


func _picture_frozen() -> bool:
	return world.render_target_update_mode == SubViewport.UPDATE_DISABLED


## Applies a render size held back while the picture was frozen.
func _apply_pending_size() -> void:
	if _pending_size != Vector2i.ZERO and not _picture_frozen():
		_set_render_size(_pending_size)


func _enter_tree() -> void:
	add_to_group(GROUP)
	HUD.set_feed(self)
	Link.blackout_started.connect(_on_blackout_started)
	Link.blackout_ended.connect(_on_blackout_ended)
	if Link.is_blackout():
		_on_blackout_started(Link.blackout_remaining())
	GameState.camera_tier_changed.connect(apply_tier)
	apply_tier(GameState.camera_tier)


func _exit_tree() -> void:
	# Only if still ours: a FeedView freed in the same frame another one enters
	# must not unregister the new one.
	if HUD.get("_feed") == self:
		HUD.set_feed(null)
	Link.blackout_started.disconnect(_on_blackout_started)
	Link.blackout_ended.disconnect(_on_blackout_ended)
	GameState.camera_tier_changed.disconnect(apply_tier)


## Loss of signal: the last received frame freezes (the viewport stops
## rendering, its texture keeps the last image) and turns grey with static.
func _on_blackout_started(_duration: float) -> void:
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_post.set_shader_parameter("lost", 1.0)


func _on_blackout_ended() -> void:
	world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_post.set_shader_parameter("lost", 0.0)
	_apply_pending_size()  # a tier picked during the blackout
	# The stream reconnects with a hiccup (if fair). A band shift, not a freeze:
	# the picture must start moving again the moment the link is back.
	glitch.trigger(false, "shift")


func camera() -> Camera3D:
	return world.get_camera_3d()


## World position -> position in this control's (= HUD) coordinates.
func project(world_pos: Vector3) -> Vector2:
	var cam := camera()
	if cam == null:
		return Vector2.ZERO
	var r := _feed_rect()
	return r.position + cam.unproject_position(world_pos) / Vector2(world.size) * r.size


func is_behind(world_pos: Vector3) -> bool:
	var cam := camera()
	return cam == null or cam.is_position_behind(world_pos)


## Blocks stream glitches for `seconds` (call when a hazard is about to reach the craft).
func suppress_glitch(seconds: float) -> void:
	glitch.suppress(seconds)


## Debug F6: glitch now, ignoring the fairness guards.
func force_glitch() -> void:
	glitch.trigger(true)


## CB-001 §1: applies Tuning.CAMERA_TIERS[tier - 1]: viewport size (native =
## the feed rect in window pixels), upscale filter, post-shader params, AA and
## the glitch rate. Called when GameState.camera_tier changes and on entering
## the tree; works at runtime. MarsEnvironment follows the tier by itself.
## While a quality is set the tier is only remembered.
func apply_tier(new_tier: int) -> void:
	tier = clampi(new_tier, 1, Tuning.CAMERA_TIERS.size())
	if quality >= 0.0:
		set_quality(quality)   # same picture; picks up a new graphics quality's AA
		return
	# The picture at the graphics quality's floor; the glitches stay the camera's.
	var t: Dictionary = Tuning.CAMERA_TIERS[GraphicsSettings.look_tier(tier) - 1]
	_set_render_size(_tier_size(t))
	_apply_look(t)
	glitch.rate = float(Tuning.CAMERA_TIERS[tier - 1].get("glitch_rate", 1.0))
	apply_render_scale()


## Playtest amendment: the launch-to-landing camera, which degrades with the
## distance from Earth instead of stepping through tiers. 1.0 = native/HDR,
## 0.0 = about Mk I; cheap enough to tween every frame.
func set_quality(q: float) -> void:
	quality = clampf(q, 0.0, 1.0)
	var native := _tier_size({"size": Vector2i.ZERO})
	# Resolution blends geometrically, in exact 16:9 steps.
	var k := roundi(20.0 * pow(native.y / 180.0, quality))
	var size_now := native if quality >= 1.0 else Vector2i(16, 9) * k
	_set_render_size(size_now)
	var levels := roundf(32.0 * pow(8.0, quality))
	var lost_q := 1.0 - quality
	_apply_look({"levels": levels, "dither": 2.0 * lost_q * lost_q, "grain": 0.04 * lost_q,
		"scanlines": 0.025 * lost_q, "linear": quality >= 0.5,
		"aa": "msaa2" if quality >= 0.85 else ("fxaa" if quality >= 0.5 else "")})
	glitch.retune(lerpf(1.0, float(Tuning.CAMERA_TIERS[-1]["glitch_rate"]), quality))
	if quality >= 0.95:
		quality_label = "NATIVE · HDR"
	else:
		var colour := "FULL COLOUR" if levels >= 200.0 else "%d-BIT" % (3 * roundi(log(levels) / log(2.0)))
		quality_label = "%d×%d · %s" % [size_now.x, size_now.y, colour]


## Returns to the camera tier's picture.
func clear_quality() -> void:
	quality = -1.0
	quality_label = ""
	apply_tier(tier)


func _apply_look(t: Dictionary) -> void:
	var linear: bool = t.get("linear", false)
	_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if linear else CanvasItem.TEXTURE_FILTER_NEAREST
	_post.set_shader_parameter("smooth_sample", linear)
	_post.set_shader_parameter("levels", float(t.get("levels", 32.0)))
	_post.set_shader_parameter("dither_strength", float(t.get("dither", 0.0)))
	_post.set_shader_parameter("grain", float(t.get("grain", 0.0)))
	_post.set_shader_parameter("scanline_strength", float(t.get("scanlines", 0.0)))
	var aa := _quality_aa(t.get("aa", ""))
	world.msaa_3d = {"msaa2": Viewport.MSAA_2X, "msaa4": Viewport.MSAA_4X}.get(aa, Viewport.MSAA_DISABLED)
	world.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == "fxaa" else Viewport.SCREEN_SPACE_AA_DISABLED


## The tier's anti-aliasing at the graphics quality (GraphicsSettings): the
## native tier's MSAA drops to FXAA on Low and doubles to 4x on Ultra; the
## low-resolution tiers keep theirs (part of the look).
static func _quality_aa(aa: String) -> String:
	if aa != "msaa2":
		return aa
	match GraphicsSettings.level():
		GraphicsSettings.LOW:
			return "fxaa"
		GraphicsSettings.ULTRA:
			return "msaa4"
	return aa


## The player's resolution scale (GraphicsSettings), on native-size tiers only:
## the low-resolution tiers are the look, not a cost to cut.
func apply_render_scale() -> void:
	var native: bool = Tuning.CAMERA_TIERS[GraphicsSettings.look_tier(tier) - 1].get("size", Tuning.FEED_SIZE) == Vector2i.ZERO
	GraphicsSettings.current.scale_viewport(world, native)


## The tier's render size; (0,0) means native: the feed rect in real window
## pixels (so a Retina screen renders at full density).
func _tier_size(t: Dictionary) -> Vector2i:
	var s: Vector2i = t.get("size", Tuning.FEED_SIZE)
	if s != Vector2i.ZERO:
		return s
	var r := _feed_rect().size
	var root := get_tree().root if is_inside_tree() else null
	# Headless reports a tiny dummy window; keep the logical size there.
	if root != null and root.get_visible_rect().size.x > 0.0 and DisplayServer.get_name() != "headless":
		r *= Vector2(root.size) / root.get_visible_rect().size
	if r.x < 16.0 or r.y < 9.0:
		r = Vector2(1600, 900)
	return Vector2i(r.round())
