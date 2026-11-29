extends Control
## The card before the final fight (CB-003 §6.1, CB-005): the readiness
## checklist, and ENGAGE only once all of it is met (FIT OUT while only modules
## are missing: Main checks again at the loadout). The hub shows it and listens.
## Owner: final boss.
##
## Run:  tools/godot.sh --path . res://bosses/silence/SilenceBriefing.tscn
##       (standalone, ENGAGE opens the arena)

signal engage
signal back

const ARENA := "res://bosses/silence/SilenceArena.tscn"

var engage_button: Button
var site_open := true   # false before the final chapter: the list can only be read


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.015, 0.02, 0.96)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size.x = 620.0
	centre.add_child(box)
	var card := Bosses.briefing(Bosses.FINAL)
	box.add_child(HudStyle.label(str(card["name"]).to_upper(), 40, HudStyle.TEXT, "caps_bold"))
	box.add_child(HudStyle.label("THREAT: %s · %s" % [card["threat"], card["warning"]], 16,
			HudStyle.AMBER, "caps"))
	box.add_child(HSeparator.new())
	for i in Bosses.readiness(Bosses.FINAL):
		box.add_child(HudStyle.label("%s  %s" % ["✔" if i["done"] else "✖", i["item"]], 18,
				HudStyle.CYAN if i["done"] else HudStyle.TEXT_DIM, "mono"))
	if not site_open:  # what chapter 7 waits on besides the list
		box.add_child(HudStyle.label("%s  Command Hab tier 3" % ["✔" if Buildings.tier("command_hab") >= 3
				else "✖"], 18, HudStyle.TEXT_DIM, "mono"))
	box.add_child(HSeparator.new())
	var ready := site_open and Bosses.can_fit_out(Bosses.FINAL)
	var words := "Not ready" if not ready else ("Engage" if Bosses.can_enter(Bosses.FINAL) else "Fit out")
	engage_button = _button(words, func() -> void: engage.emit())
	engage_button.disabled = not ready
	box.add_child(engage_button)
	box.add_child(_button("Back", func() -> void: back.emit()))
	if get_tree().current_scene == self:
		engage.connect(func() -> void: get_tree().change_scene_to_file(ARENA))
		back.connect(func() -> void: get_tree().change_scene_to_file("res://Main.tscn"))


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.add_theme_font_override("font", HudStyle.font("caps_bold", 18))
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(action)
	return b
