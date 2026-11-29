class_name GraphicsSettings
extends RefCounted
## The player's graphics, frame-rate and volume settings: saved to user://settings.cfg and
## applied to the window and the renderer. The Esc menu (SettingsMenu) edits them.
##
## Quality presets only change how expensive the effects are (shadow maps, ambient
## occlusion, volumetric fog, glow); which effects are on stays with the camera
## tiers (Tuning.CAMERA_TIERS), so the Mk I feed keeps its look on every preset.
## Resolution scale applies where the camera renders at native size (Mk IV, the
## launch, the globe), never to the low-resolution feeds.

const PATH := "user://settings.cfg"
const QUALITY_NAMES: Array[String] = ["Low", "Medium", "High", "Ultra"]
const SCALES: Array[float] = [0.5, 0.67, 0.75, 0.85, 1.0]
const FPS_CAPS: Array[int] = [30, 60, 90, 120, 144, 165, 240, 0]  # 0 = unlimited
const DISPLAY_NAMES: Array[String] = ["Windowed", "Fullscreen"]

## Per quality: shadow atlas size, soft shadow filter, SSAO quality and half
## size, volumetric fog froxel size and depth, bicubic glow upscale.
const PRESETS: Array[Dictionary] = [
	{"shadow_size": 1024, "shadow_soft": RenderingServer.SHADOW_QUALITY_HARD,
		"ssao": RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, "ssao_half": true, "fog": 32, "glow_bicubic": false},
	{"shadow_size": 2048, "shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"ssao": RenderingServer.ENV_SSAO_QUALITY_LOW, "ssao_half": true, "fog": 48, "glow_bicubic": false},
	{"shadow_size": 4096, "shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"ssao": RenderingServer.ENV_SSAO_QUALITY_MEDIUM, "ssao_half": true, "fog": 64, "glow_bicubic": true},
	{"shadow_size": 8192, "shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		"ssao": RenderingServer.ENV_SSAO_QUALITY_HIGH, "ssao_half": false, "fog": 128, "glow_bicubic": true},
]

## The settings in use (loaded on first access).
static var current: GraphicsSettings:
	get:
		if current == null:
			current = GraphicsSettings.new()
			current.load_file()
		return current

var quality := 2          # index into QUALITY_NAMES; High = Godot's defaults
var render_scale := 1.0
var display := 0          # index into DISPLAY_NAMES
var vsync := true
var max_fps := 0          # 0 = unlimited (VSync still caps it when on)
var show_fps := false
var volumes := AudioSettings.defaults()  # channel -> 0..1, see AudioSettings


func load_file(path := PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	quality = clampi(int(cfg.get_value("graphics", "quality", quality)), 0, QUALITY_NAMES.size() - 1)
	render_scale = clampf(float(cfg.get_value("graphics", "render_scale", render_scale)), SCALES[0], 1.0)
	display = clampi(int(cfg.get_value("graphics", "display", display)), 0, DISPLAY_NAMES.size() - 1)
	vsync = bool(cfg.get_value("graphics", "vsync", vsync))
	max_fps = maxi(int(cfg.get_value("graphics", "max_fps", max_fps)), 0)
	show_fps = bool(cfg.get_value("graphics", "show_fps", show_fps))
	for id: String in volumes:
		volumes[id] = clampf(float(cfg.get_value("audio", id, volumes[id])), 0.0, 1.0)


func save_file(path := PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality", quality)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("graphics", "display", display)
	cfg.set_value("graphics", "vsync", vsync)
	cfg.set_value("graphics", "max_fps", max_fps)
	cfg.set_value("graphics", "show_fps", show_fps)
	for id: String in volumes:
		cfg.set_value("audio", id, volumes[id])
	if cfg.save(path) != OK:
		push_warning("GraphicsSettings: could not save %s" % path)


## Applies everything: renderer quality, frame cap, window, and the resolution
## scale of every native-size view in `tree`.
func apply(tree: SceneTree) -> void:
	var p: Dictionary = PRESETS[quality]
	RenderingServer.directional_shadow_atlas_set_size(p["shadow_size"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p["shadow_soft"])
	RenderingServer.positional_soft_shadow_filter_set_quality(p["shadow_soft"])
	RenderingServer.environment_set_ssao_quality(p["ssao"], p["ssao_half"], 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_volumetric_fog_volume_size(p["fog"], p["fog"])
	RenderingServer.environment_glow_set_use_bicubic_upscale(p["glow_bicubic"])
	Engine.max_fps = max_fps
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(
				DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if display == 1 else DisplayServer.WINDOW_MODE_WINDOWED
		var mode := DisplayServer.window_get_mode()
		var is_full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
				or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if is_full != (display == 1):
			DisplayServer.window_set_mode(want)
	if tree != null:
		scale_viewport(tree.root, true)
		for feed: Node in tree.get_nodes_in_group(FeedView.GROUP):
			(feed as FeedView).apply_render_scale()


## Sets `vp`'s 3D resolution scale: the setting when `native`, else 1 (a feed
## already rendering at a fixed low resolution).
func scale_viewport(vp: Viewport, native: bool) -> void:
	var s := render_scale if native else 1.0
	vp.scaling_3d_scale = s
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
