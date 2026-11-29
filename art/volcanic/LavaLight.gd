class_name LavaLight
extends OmniLight3D
## The light hot lava throws on the rock and the rover beside it. Shown from
## `min_quality` up (none on Low, LavaFX), dimmed by `heat` as the lava cools,
## and faded out in the distance. No shadows. Re-applies when the graphics
## quality changes.

var min_quality := GraphicsSettings.MEDIUM
var base_energy := 2.0
## 0 cold .. 1 molten.
var heat := 1.0: set = set_heat


func _init(color := LavaFX.LIGHT, energy := 2.0, reach := 8.0,
		from_quality := GraphicsSettings.MEDIUM) -> void:
	name = "LavaLight"
	light_color = color
	base_energy = energy
	omni_range = reach
	omni_attenuation = 1.3
	min_quality = from_quality
	shadow_enabled = false
	light_specular = 0.35
	distance_fade_enabled = true
	distance_fade_begin = 55.0
	distance_fade_length = 20.0
	set_meta(GraphicsQuality.MANAGED, true)
	apply_quality()


func _enter_tree() -> void:
	if not GameState.camera_tier_changed.is_connected(_on_look):
		GameState.camera_tier_changed.connect(_on_look)
	apply_quality()


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_on_look):
		GameState.camera_tier_changed.disconnect(_on_look)


## True when this light is drawn at the current quality.
func enabled() -> bool:
	return LavaFX.at_least(min_quality) and LavaFX.light_gain() > 0.0


func set_heat(v: float) -> void:
	heat = clampf(v, 0.0, 1.0)
	apply_quality()


func apply_quality() -> void:
	var on := enabled() and heat > 0.01
	visible = on
	light_energy = base_energy * LavaFX.light_gain() * heat if on else 0.0
	light_volumetric_fog_energy = LavaFX.LIGHT_FOG[LavaFX.quality()]


func _on_look(_tier: int) -> void:
	apply_quality()
