class_name ResultsScreen
extends Control
## After a run or dig (CB-002 §2.3). The yields are Sieve.process() and are earned
## as the screen opens, so quitting mid-animation loses nothing. A craft that came
## back gets the "Back safe" page: it tips its box into a hopper and the counters
## tick up (BankedSequence, BankedScene); CONTINUE (Space) skips the animation
## first. Anything else ("destroyed" | "battery") gets the "Rover lost" page: the
## wreck (WreckScene), what was lost and what was kept. Then emits `done`. Owner: D.
##
## Set `result` (RunState.finish()) and `refinery_tier` before adding it.
## Run alone: tools/godot.sh --path . res://scenes/Results.tscn -- --results-sample
## Capture:   ... -- --capture=out/results.png --capture-after=5 --results-sample
##            [--results-lost | --results-flat]

signal done

const Sieve := preload("res://data/Sieve.gd")
var result := {}
var refinery_tier := 0

var sequence: BankedSequence  # null on the "Rover lost" page
var scene: BankedScene        # likewise
var wreck: WreckScene         # null on the "Back safe" page
var waiting := false          # someone is still talking: --autoplay stays on
var dings := 0                # counter ticks heard, and final chimes
var chimes := 0

var _yields := {}
var _shown: Array[String] = []  # the bins: what this site and haul can give
var _ticked := 0
var _last_ding := -1.0
var _t := 0.0
var _idle := 0.0   # time on the finished breakdown, for --autoplay
var _sent := false
var _stage_label: Label
var _counts := {}  # resource id -> Label
var _continue: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if get_tree().current_scene == self and GameState.has_arg("--results-sample"):
		_sample()
	_yields = Sieve.earnings(result, refinery_tier)
	Economy.earn(_yields)
	var here: Array = Sieve.minerals(str(result.get("site_id", "")), "dig") if _layer() == "dig" \
			else Sieve.surface_row(result).keys()
	_shown = Economy.RESOURCES.filter(func(r: String) -> bool:
		return not _from_chase() and (_yields[r] > 0 or r in here))
	if result.get("reason", "returned") == "returned":
		sequence = BankedSequence.new(_yields)
		_build_banked()
	else:
		_build_lost()
	if _from_chase() and GameState.demo_mode:
		_t = BankedSequence.end_s()   # no empty box to pour: the demo is timed
	_refresh()


func _process(delta: float) -> void:
	advance(delta)


## Moves the animation on by `delta` seconds.
func advance(delta: float) -> void:
	if _is_final():
		_idle += delta
		var wait := Tuning.BANKED_AUTO_CONTINUE_S if sequence != null else Tuning.LOST_AUTO_CONTINUE_S
		if GameState.has_arg("--autoplay") and _idle >= wait and not waiting:
			_finish()
	_t += delta
	_refresh()
	_sound()


func time() -> float:
	return _t


## Back safe: "tip" | "pour" | "settle" | "turn". Lost: "wreck".
func stage() -> String:
	return BankedSequence.stage(_t) if sequence != null else "wreck"


func button(id: String) -> Button:
	return _continue if id == "continue" else null


## F1 / Shift+Enter: straight on.
func proceed() -> void:
	_skip()
	_finish()


func _press() -> void:
	if not _is_final():
		_skip()
	elif sequence != null or _t >= Tuning.LOST_PRESS_GUARD_S:
		_finish()


## The animation, if any, is over and the totals stand.
func _is_final() -> bool:
	return sequence == null or stage() == "turn"


func _skip() -> void:
	if _is_final():
		return
	_t = BankedSequence.end_s()
	_ticked = _total(_yields)  # no dings for what was skipped
	_refresh()
	_sound()


## A coin ding as the counters climb, rising in pitch, and a chime at the end.
func _sound() -> void:
	if sequence == null or _total(_yields) == 0:
		return
	var now := _total(sequence.shown(_t))
	if now > _ticked and _t - _last_ding >= Tuning.BANKED_DING_GAP_S:
		_ticked = now
		_last_ding = _t
		dings += 1
		Audio.sfx("coin", 1.0 + 0.8 * now / _total(_yields))
	if chimes == 0 and stage() in ["settle", "turn"]:
		chimes = 1
		Audio.sfx("chime")


static func _total(amounts: Dictionary) -> int:
	var n := 0
	for r: String in amounts:
		n += int(amounts[r])
	return n


## A 3D scene full screen, for words to go over: drawn at the window's real
## pixels (the canvas is stretched, so a container's own size would be soft on a
## dense screen), with a soft shade behind the words at the top and the foot.
func _add_view(content: Node3D) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var picture := TextureRect.new()
	picture.texture = view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	resized.connect(_fit_view.bind(view))
	_fit_view(view)
	GraphicsSettings.current.scale_viewport(view, true)
	view.add_child(content)
	_add_shade(Control.PRESET_TOP_WIDE, 0.0, 0.25, 0.4)
	_add_shade(Control.PRESET_BOTTOM_WIDE, 1.0, -0.32, 0.55)


func _fit_view(view: SubViewport) -> void:
	var pixels := size
	var window := get_tree().root
	if DisplayServer.get_name() != "headless":
		pixels *= Vector2(window.size) / window.get_visible_rect().size
	view.size = Vector2i(pixels.round()).max(Vector2i(16, 9))


## A band along one edge, darkest (`alpha`) at that edge and gone `reach` of the
## screen's height away from it.
func _add_shade(preset: LayoutPreset, edge: float, reach: float, alpha: float) -> void:
	var fade := Gradient.new()
	fade.set_color(0, Color(0.06, 0.02, 0.02, alpha))
	fade.set_color(1, Color(0.06, 0.02, 0.02, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.fill_from = Vector2(0.0, edge)
	texture.fill_to = Vector2(0.0, 1.0 - edge)
	var shade := TextureRect.new()
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(preset)
	shade.anchor_top = edge + minf(reach, 0.0)
	shade.anchor_bottom = edge + maxf(reach, 0.0)
	add_child(shade)


func _add_head(title: String, color: Color) -> VBoxContainer:
	var head := VBoxContainer.new()
	head.position = Vector2(HudStyle.INSET, HudStyle.INSET)
	head.add_child(HudStyle.text(_where(), 13, HudStyle.AMBER, "caps"))
	head.add_child(HudStyle.text(title, 44, color, "bold"))
	add_child(head)
	return head


## Bottom of the screen, growing upwards.
func _add_foot() -> VBoxContainer:
	var foot := VBoxContainer.new()
	foot.add_theme_constant_override("separation", 18)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	foot.offset_bottom = -HudStyle.INSET
	add_child(foot)
	return foot


func _build_banked() -> void:
	scene = BankedScene.new()
	_add_view(scene)
	scene.setup(sequence, Loadout.chassis, Loadout.modules)

	var head := _add_head("Back safe", HudStyle.TEXT)
	var banked := int(result.get("banked", 0))
	var news := "%d units banked safely" % banked if banked > 0 \
			else "Nothing was banked, so there is nothing to sieve"
	if _from_chase():
		# Main passes "returned" here; the chase's own result says how it ended.
		var chase: Dictionary = GameState.results.get("chase", {})
		news = "Echo destroyed" if chase.get("reason", "") == "destroyed" else "The rover got away"
	head.add_child(HudStyle.text(news, 20, HudStyle.TEXT))
	var left := int(result.get("lost", 0))
	if left > 0:
		head.add_child(HudStyle.text("%d unbanked units left behind" % left, 17, HudStyle.AMBER))

	var foot := _add_foot()
	var bins := HBoxContainer.new()
	bins.alignment = BoxContainer.ALIGNMENT_CENTER
	bins.add_theme_constant_override("separation", 64)
	for r: String in _shown:
		var bin := HBoxContainer.new()
		bin.add_theme_constant_override("separation", 12)
		bin.add_child(ResourceIcon.make(r, 48))
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 0)
		words.add_child(HudStyle.text(Economy.NAMES[r], 13, ResourceIcon.color(r), "caps_bold"))
		_counts[r] = HudStyle.text("+0", 34, HudStyle.TEXT, "mono")
		_counts[r].custom_minimum_size.x = 90.0
		words.add_child(_counts[r])
		# The sieve's breakdown: what this site's regolith gives.
		var rate: float = Sieve.surface_row(result).get(r, 0.0) \
				* Tuning.REFINERY_MULT[clampi(refinery_tier, 0, Tuning.REFINERY_MULT.size() - 1)]
		var how := "mined in the dig" if _layer() == "dig" else "%s per 10 sieved" % String.num(rate, 1)
		words.add_child(HudStyle.text(how, HudStyle.SMALL, HudStyle.TEXT_DIM))
		bin.add_child(words)
		bins.add_child(bin)
	foot.add_child(bins)
	_stage_label = HudStyle.text("", 13, HudStyle.CYAN, "caps_bold")
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_label.visible = not _from_chase()   # nothing in the box to talk about
	foot.add_child(_stage_label)
	foot.add_child(_continue_button())


## The page after a won chase: no cargo, only the rover home.
func _from_chase() -> bool:
	return result.get("kind", "") == "chase"


## Which of the site's two tables this result was paid from.
func _layer() -> String:
	return "dig" if result.get("kind", "") == "dig" else "surface"


func _where() -> String:
	var site: String = result.get("site_id", "")
	var where: String = SiteCatalog.site(site).get("name", site.capitalize())
	if result.get("kind", "") != "dig" and result.has("distance"):
		where += " · %.1f km" % (float(result["distance"]) / 1000.0)
	return where


func _finish() -> void:
	if _sent:
		return
	_sent = true
	Audio.sfx("click")
	done.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_press()


func _build_lost() -> void:
	var reason: String = result.get("reason", "destroyed")
	# A run says whether the craft was lost; a dig loses it unless it returned.
	var craft_lost: bool = result.get("craft_lost", true)
	var flat := reason == "battery"
	wreck = WreckScene.new()
	_add_view(wreck)
	wreck.setup(not flat)

	var head := _add_head("ROVER LOST" if craft_lost else "BATTERY EMPTY", HudStyle.RED)
	var cause := "The rover was destroyed"
	if flat:
		cause = "Battery empty" if craft_lost else "The rover stopped where it stood"
	head.add_child(HudStyle.text(cause, 20, HudStyle.TEXT))

	var foot := _add_foot()
	var columns := HBoxContainer.new()
	columns.alignment = BoxContainer.ALIGNMENT_CENTER
	columns.add_theme_constant_override("separation", 96)
	foot.add_child(columns)

	var gone := _column(columns, "LOST", HudStyle.AMBER)
	var lost := int(result.get("lost", 0))
	gone.add_child(HudStyle.text("%d unbanked units" % lost if lost > 0 else "No unbanked cargo",
			22, HudStyle.TEXT))
	if craft_lost:
		gone.add_child(HudStyle.text("The rover, with its chassis and paid modules", 17, HudStyle.TEXT))

	var kept := _column(columns, "KEPT", HudStyle.CYAN)
	var banked := int(result.get("banked", 0))
	kept.add_child(HudStyle.text("%d units banked" % banked if banked > 0 else "Nothing was banked",
			22, HudStyle.TEXT))
	if not craft_lost:
		kept.add_child(HudStyle.text("Rover recovered: chassis and modules", 17, HudStyle.TEXT))
	if banked > 0:
		var store := HBoxContainer.new()
		store.add_theme_constant_override("separation", 10)
		for r: String in _shown:
			store.add_child(ResourceIcon.make(r, 28))
			var count := HudStyle.text("+%d" % _yields[r], 22, HudStyle.TEXT, "mono")
			count.custom_minimum_size.x = 56.0
			store.add_child(count)
		kept.add_child(store)
	foot.add_child(_continue_button())


func _column(row: HBoxContainer, title: String, color: Color) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.add_child(HudStyle.text(title, 13, color, "caps_bold"))
	row.add_child(column)
	return column


func _continue_button() -> Button:
	_continue = Button.new()
	_continue.flat = true
	_continue.focus_mode = Control.FOCUS_NONE
	_continue.add_theme_font_override("font", HudStyle.font("caps_bold", 17))
	_continue.add_theme_font_size_override("font_size", 17)
	_continue.add_theme_color_override("font_color", HudStyle.CYAN)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		_continue.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_continue.pressed.connect(_press)
	return _continue


func _refresh() -> void:
	_continue.text = "CONTINUE · SPACE" if _is_final() else "SKIP · SPACE"
	if sequence == null:
		wreck.update(_t)
		return
	_stage_label.text = {"tip": "Tipping the box", "pour": "Collecting",
			"settle": "Added to store", "turn": "Added to store"}[stage()].to_upper()
	var shown := sequence.shown(_t)
	for r: String in _counts:
		_counts[r].text = "+%d" % shown[r]
	scene.update(_t)


## Captures and standalone runs only.
func _sample() -> void:
	Loadout.set_chassis("prospector")
	for m: String in ["shield", "cargo_bay", "sensors"]:
		Loadout.toggle_module(m)
	var flat := GameState.has_arg("--results-flat")
	var lost := flat or GameState.has_arg("--results-lost")
	var reason := "battery" if flat else ("destroyed" if lost else "returned")
	result = {"reason": reason, "site_id": "deep_canyon", "kind": "prospect", "distance": 1840.0,
			"banked": 34, "lost": 6 if lost else 0, "craft_lost": reason == "destroyed"}
