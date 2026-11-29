extends Control
## Capture of the dig HUD with docs/design/13's values, over the dig's map preview
## stand-in (a flat background). Not part of the game. Owner: D.
## tools/godot.sh --path . res://hud/test/DigHudPreview.tscn -- --capture=out/dig_hud.png

const DigHud := preload("res://hud/DigHud.gd")
const STATE := {
	"site_title": "Ash Ridge", "layer": 2, "shadow_m": 60.0,
	"layers": [
		{"id": 1, "name": "Regolith · caves", "depth_m": 10, "explored": 0.64, "locked": false, "reason": ""},
		{"id": 2, "name": "Sandstone", "depth_m": 25, "explored": 0.31, "locked": false, "reason": ""},
		{"id": 3, "name": "Basalt", "depth_m": 45, "explored": 0.0, "locked": true, "reason": "Needs Drill Mk II"},
		{"id": 4, "name": "Deep crust · radio shadow", "depth_m": 70, "explored": 0.0, "locked": true,
			"reason": "Programs only · Cable relay"},
		{"id": 5, "name": "Magma margin", "depth_m": 100, "explored": 0.0, "locked": true,
			"reason": "Needs Active cooling"}],
	"mode": "program", "program_locked": false, "battery": 0.61, "cargo": 7, "cargo_max": 16,
	"drill_tier": 1, "counts": {"lumenite": 2, "iron": 0},
}


func _ready() -> void:
	var back := ColorRect.new()
	back.color = Color("0c0709")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	HUD.clear()
	HUD.set_mode("dig_layers")
	Link.delay = 5.0
	HUD.set_objective("OBJECTIVE", "Fill cargo and get back to the shaft\nbefore the battery drops below 30%.",
			7.0 / 16.0, "Cargo 7 / 16")
	var layer := CanvasLayer.new()
	add_child(layer)
	var hud := DigHud.new()
	layer.add_child(hud)
	hud.apply(STATE)
	if GameState.has_arg("--busy"):  # everything the shared HUD can add, for overlaps
		HUD.notify("SONAR PING · 4 TILES MAPPED", "delay", 30.0, "Ice deposit north-east of shaft")
		HUD.banner("GAS AHEAD", "danger")
		Link.radio_arrived.emit("launch_delay_03", 5.0)
