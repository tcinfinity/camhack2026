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

## Add the mission's 3D scene (with its Camera3D) under this viewport.
var world: SubViewport
var _rect: TextureRect
var _post: ShaderMaterial
## Stream glitches; the HUD reads its tag fields.
var glitch: GlitchFX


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
	_rect = TextureRect.new()
	_rect.name = "Screen"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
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


func _enter_tree() -> void:
	add_to_group("feed_view")
	HUD.set_feed(self)
	Link.blackout_started.connect(_on_blackout_started)
	Link.blackout_ended.connect(_on_blackout_ended)
	if Link.is_blackout():
		_on_blackout_started(Link.blackout_remaining())


func _exit_tree() -> void:
	HUD.set_feed(null)
	Link.blackout_started.disconnect(_on_blackout_started)
	Link.blackout_ended.disconnect(_on_blackout_ended)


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
	return cam.unproject_position(world_pos) / Vector2(world.size) * size


func is_behind(world_pos: Vector3) -> bool:
	var cam := camera()
	return cam == null or cam.is_position_behind(world_pos)


## Blocks stream glitches for `seconds` (call when a hazard is about to reach the craft).
func suppress_glitch(seconds: float) -> void:
	glitch.suppress(seconds)


## Debug F6: glitch now, ignoring the fairness guards.
func force_glitch() -> void:
	glitch.trigger(true)
