class_name ShotDissolve
extends TextureRect
## Cross-dissolve between two camera shots: grab() keeps the last rendered
## frame of a feed on top and fades it away over the new one. Put it under the
## shot's 2D overlay. Also passes the camera quality for the distance from
## Earth to the feed. Owner: E.

var _seconds := 1.0
var _left := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


## Call before changing what the feed shows.
func grab(feed: FeedView, seconds: float) -> void:
	if DisplayServer.get_name() == "headless":
		return   # nothing is rendered, so there is no frame to keep
	var image := feed.world.get_texture().get_image()
	if image == null or image.is_empty():
		return
	texture = ImageTexture.create_from_image(image)
	_seconds = maxf(seconds, 0.01)
	_left = _seconds
	modulate.a = 1.0
	show()


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	modulate.a = smoothstep(0.0, 1.0, _left / _seconds)
	if _left <= 0.0:
		hide()
		texture = null


## FeedView.set_quality(q): 1 at Earth, falling with distance. In steps of
## 0.05, so the render target is not resized every frame.
static func set_quality(feed: FeedView, q: float) -> void:
	var step := snappedf(clampf(q, 0.0, 1.0), 0.05)
	if feed.has_method("set_quality") and step != feed.get_meta("quality", -1.0):
		feed.set_meta("quality", step)
		feed.call("set_quality", step)
