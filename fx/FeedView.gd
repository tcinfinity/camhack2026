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

## Add the mission's 3D scene (with its Camera3D) under this viewport.
var world: SubViewport
var _rect: TextureRect
var _post: ShaderMaterial
## Stream glitches; the HUD reads its tag fields.
var glitch: GlitchFX
## Camera tier this feed is showing (1-4). Set through apply_tier().
var tier := 1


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
	if is_inside_tree() and Tuning.CAMERA_TIERS[tier - 1].get("size", Tuning.FEED_SIZE) == Vector2i.ZERO:
		world.size = _tier_size(Tuning.CAMERA_TIERS[tier - 1])
		_post.set_shader_parameter("feed_size", Vector2(world.size))


func _enter_tree() -> void:
	add_to_group("feed_view")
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
func apply_tier(new_tier: int) -> void:
	tier = clampi(new_tier, 1, Tuning.CAMERA_TIERS.size())
	var t: Dictionary = Tuning.CAMERA_TIERS[tier - 1]
	world.size = _tier_size(t)
	var linear: bool = t.get("linear", false)
	_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if linear else CanvasItem.TEXTURE_FILTER_NEAREST
	_post.set_shader_parameter("feed_size", Vector2(world.size))
	_post.set_shader_parameter("smooth_sample", linear)
	_post.set_shader_parameter("levels", float(t.get("levels", 32.0)))
	_post.set_shader_parameter("dither_strength", float(t.get("dither", 0.0)))
	_post.set_shader_parameter("grain", float(t.get("grain", 0.0)))
	_post.set_shader_parameter("scanline_strength", float(t.get("scanlines", 0.0)))
	var aa: String = t.get("aa", "")
	world.msaa_3d = Viewport.MSAA_2X if aa == "msaa2" else Viewport.MSAA_DISABLED
	world.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == "fxaa" else Viewport.SCREEN_SPACE_AA_DISABLED
	glitch.rate = float(t.get("glitch_rate", 1.0))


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
