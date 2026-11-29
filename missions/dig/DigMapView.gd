extends Control
## The dig screen's left side (docs/design/10-deep-dig.png): the side-on map as sonar
## has it, the radio shadow, the bot from the last ping, its estimated position now
## and the preview path. Draws only what it is given: the survey from telemetry, so
## unmapped tiles stay dark. Owner: C.

const TILE := 28.0
## Top left of the grid, in HUD space: under the HUD's link block, left of the editor.
const ORIGIN := Vector2(196.0, 222.0)
const HEADER_X := 524.0  # right of the HUD's link block
const DISCOVERY_S := 6.0

const SKY := Color("1e1317")
const ROCK_DARK := Color("120d10")
const SURFACE := Color("8a4a2e")
const GRID := Color(1, 1, 1, 0.045)
const TUNNEL := Color("24171a")
const STRATA := {"regolith": Color("6e3a27"), "sandstone": Color("593023"),
	"basalt": Color("422d31"), "crust": Color("2c2027"), "magma": Color("5c1f10")}
const GAS := Color("6b7d4e")
const ORE := {"lumenite": Color("6fe3e8"), "iron": Color("9aa6b8"), "ice": Color("e8f6ff"),
	"vantrium": Color("c9b6ff"), "areite": Color("ff7ad9"), "solite": Color("ffc46b")}
const ECHO_TEXT := {"unknown": ["DENSE ECHO", "unmapped · rare ore?"],
	"rare": ["ECHO · RARE ORE", ""], "void": ["ECHO · VOID", ""], "gas": ["ECHO · GAS", "do not drill"]}

var title := ""
var survey := {"tiles": {}, "seq": 0}
var live := {}  # the displayed telemetry
var path: Array[Dictionary] = []  # preview [{pos, t}]
var estimate := Vector2i.ZERO  # where the bot probably is by now
var new_tiles := 0
var now := 0.0
var ping_period := 4.0
var news_head := ""  # the latest event, "" once it has had its time
var _news_sub := ""
var _news_color := HudStyle.TEXT
var _news_left := 0.0
var discovery := ""  # a mineral just found for the first time, "" after its time
var _discovery_left := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## A new sonar picture (DigWorld.survey() as telemetry carried it).
func show_picture(picture: Dictionary) -> void:
	survey = picture
	queue_redraw()


## 1 at the rig, Tuning.DIG_LINK_AT_SHADOW just above the shadow, 0 below it.
static func link_strength(depth: float, shadow_m: float) -> float:
	if depth >= shadow_m:
		return 0.0
	return lerpf(1.0, Tuning.DIG_LINK_AT_SHADOW, clampf(depth / shadow_m, 0.0, 1.0))


## What just happened, in the header under the sonar note. Not a HUD notification:
## those stack at the top left, where the derrick stands. kind: a HUD kind.
func show_news(head: String, sub: String, kind: String, seconds: float) -> void:
	news_head = head
	_news_sub = sub
	_news_color = HudStyle.kind_color(kind)
	_news_left = seconds


## A mineral found for the first time: a card over the map and a ring on the bot.
func discover(resource: String) -> void:
	discovery = resource
	_discovery_left = DISCOVERY_S


## Where the news goes: between the sonar note and the surface, right of the rig.
func news_rect() -> Rect2:
	return Rect2(HEADER_X, 150.0, 370.0, ORIGIN.y - 12.0 - 150.0)


## The derrick over the shaft, mast to lamp.
func rig_rect() -> Rect2:
	var top := _rig_foot()
	return Rect2(top + Vector2(-18, -47), Vector2(36, 47))


func _rig_foot() -> Vector2:
	var shaft: Vector2i = survey.get("shaft", Vector2i.ZERO)
	return ORIGIN + Vector2((shaft.x + 0.5) * TILE, -6)


static func cell_center(p: Vector2i) -> Vector2:
	return ORIGIN + (Vector2(p) + Vector2(0.5, 0.5)) * TILE


func _process(delta: float) -> void:
	_news_left -= delta
	if _news_left <= 0.0:
		news_head = ""
	_discovery_left -= delta
	if _discovery_left <= 0.0:
		discovery = ""
	queue_redraw()  # sonar rings, progress ring and the ping age move


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ROCK_DARK)
	if not survey.has("width"):
		return
	_draw_ground()
	_draw_features()
	_draw_path()
	_draw_bot()
	_draw_header()
	_draw_news()
	_draw_discovery()


func _draw_discovery() -> void:
	if discovery == "":
		return
	var col := ResourceIcon.color(discovery)
	var pulse := fmod(_discovery_left, 1.0)
	var bot := cell_center(survey["pos"])
	draw_arc(bot, 18.0 + 30.0 * (1.0 - pulse), 0.0, TAU, 48, Color(col, pulse), 3.0, true)
	var grid_w: float = int(survey["width"]) * TILE
	var card := Rect2(ORIGIN.x + grid_w * 0.5 - 190.0, ORIGIN.y + 24.0, 380.0, 108.0)
	draw_rect(card, Color(ROCK_DARK, 0.94))
	draw_rect(card, col, false, 2.0)
	ResourceIcon.paint(self, discovery, Rect2(card.position + Vector2(24, 22), Vector2(64, 64)))
	var x := card.position.x + 110.0
	_text(Vector2(x, card.position.y + 38.0), "NEW MINERAL", 14, HudStyle.TEXT_DIM, "caps_bold")
	_text(Vector2(x, card.position.y + 74.0), str(Economy.NAMES[discovery]).to_upper(), 30, col, "bold")
	_text(Vector2(x, card.position.y + 96.0), "first sample aboard", 14, HudStyle.TEXT, "label")


func _draw_ground() -> void:
	var w: int = survey["width"]
	var h: int = survey["height"]
	var grid := Rect2(ORIGIN, Vector2(w, h) * TILE)
	draw_rect(Rect2(0, 0, size.x, ORIGIN.y), SKY)
	for y in h:
		var magma: bool = _strata_at(y) == "magma"
		for x in w:
			var r := Rect2(ORIGIN + Vector2(x, y) * TILE, Vector2(TILE, TILE))
			var t: Dictionary = survey["tiles"].get(x + y * w, {})
			# Heat is no secret: the magma glows whether sonar has been there or not.
			if magma:
				draw_rect(r, STRATA["magma"].lightened(_grain(x, y)) if y == h - 1
					else STRATA["magma"].darkened(0.25 - _grain(x, y)))
			elif not t.is_empty():
				var col: Color = TUNNEL if t["dug"] else STRATA[t["kind"]].lightened(_grain(x, y))
				if t["gas"] and not t["dug"]:
					col = col.lerp(GAS, 0.8)
				draw_rect(r, col)
			draw_rect(r, GRID, false, 1.0)
	draw_rect(Rect2(ORIGIN + Vector2(0, -6), Vector2(grid.size.x, 6)), SURFACE)
	# Depths on the right: the HUD's status block owns the bottom left.
	for y in range(0, h + 1, 2):
		_text(Vector2(grid.end.x + 4, ORIGIN.y + y * TILE + 5), "%dm" % int(y * Tuning.DIG_TILE_M),
			12, HudStyle.TEXT_DIM, "mono")
	# The rig over the shaft, and its cable down to the bottom of the open shaft.
	var shaft: Vector2i = survey["shaft"]
	var top := _rig_foot()
	var mast := PackedVector2Array([top + Vector2(-16, 0), top + Vector2(-9, -30),
		top + Vector2(9, -30), top + Vector2(16, 0)])
	draw_polyline(mast, HudStyle.TEXT_DIM, 2.0, true)
	draw_line(top + Vector2(-13, -10), top + Vector2(11, -26), HudStyle.TEXT_DIM, 1.0, true)
	draw_line(top + Vector2(13, -10), top + Vector2(-11, -26), HudStyle.TEXT_DIM, 1.0, true)
	draw_rect(Rect2(top + Vector2(-18, -39), Vector2(36, 9)), Color("c9cbd8"))
	draw_circle(top + Vector2(0, -44), 3.0, HudStyle.RED)
	var foot := shaft
	while survey["tiles"].get(foot.x + (foot.y + 1) * w, {}).get("dug", false):
		foot.y += 1
	draw_line(top, cell_center(foot), HudStyle.AMBER, 2.0)
	draw_circle(cell_center(foot), 4.0, HudStyle.AMBER)
	# Radio shadow.
	var line_y: float = ORIGIN.y + float(survey["shadow_m"]) / Tuning.DIG_TILE_M * TILE
	draw_dashed_line(Vector2(ORIGIN.x, line_y), Vector2(grid.end.x, line_y), HudStyle.AMBER, 2.0, 9.0)
	_text(Vector2(ORIGIN.x + 8, line_y - 7),
		"RADIO SHADOW · %d m ▼ RUNS BLIND" % int(survey["shadow_m"]), 15, HudStyle.AMBER, "caps_bold")
	_text(Vector2(ORIGIN.x, ORIGIN.y + (h - 1) * TILE - 6), "MAGMA · 410°C", 15, HudStyle.RED,
		"caps_bold", HORIZONTAL_ALIGNMENT_CENTER, grid.size.x)


func _draw_features() -> void:
	var w: int = survey["width"]
	var gas_named := false
	var ore_named := {}
	var keys: Array = survey["tiles"].keys()
	keys.sort()
	for i: int in keys:
		var t: Dictionary = survey["tiles"][i]
		var p := Vector2i(i % w, i / w)
		var c := cell_center(p)
		if t["gas"] and not t["dug"] and not gas_named:
			gas_named = true
			_label(c + Vector2(22, -24), "GAS POCKET", "explodes if drilled · avoid", HudStyle.GREEN)
		if int(t["n"]) > 0 and t["echo"] != "unknown":
			var col: Color = ORE.get(t["res"], HudStyle.TEXT)
			for d: Vector3 in [Vector3(-6, -2, 7), Vector3(6, 5, 5), Vector3(5, -7, 4)]:
				_diamond(c + Vector2(d.x, d.y), d.z, col)
			if not ore_named.has(t["res"]):
				ore_named[t["res"]] = true
				_text(c + Vector2(-60, -18), "%s ×%d" % [str(t["res"]).to_upper(), t["n"]], 14, col,
					"caps_bold", HORIZONTAL_ALIGNMENT_CENTER, 120)
	var unknown: Array = survey.get("echoes", []).filter(
		func(e: Dictionary) -> bool: return e["echo"] == "unknown")
	for e: Dictionary in survey.get("echoes", []):
		var c := cell_center(e["pos"])
		var found: String = e["echo"]
		var col := HudStyle.GREEN if found == "gas" else (HudStyle.TEXT_DIM if found == "void" else HudStyle.AMBER)
		if survey["tiles"].get(e["pos"].x + e["pos"].y * w, {}).get("dug", false):
			continue
		draw_circle(c, 6.0, col)
		draw_arc(c, 13.0, 0.0, TAU, 24, Color(col, 0.6), 1.5, true)
		# One label for a cluster of unknown echoes: on its right-most, highest.
		var outshone := found == "unknown" and unknown.any(func(o: Dictionary) -> bool:
			var q: Vector2i = o["pos"]
			var p: Vector2i = e["pos"]
			return Vector2(q - p).length() <= 2.0 and (q.x > p.x or (q.x == p.x and q.y < p.y)))
		if not outshone:
			# Near the right edge the label goes left of the echo, clear of the depths.
			var at := Vector2(-150, 18) if e["pos"].x >= w - 5 else Vector2(20, -6)
			_label(c + at, ECHO_TEXT[found][0], ECHO_TEXT[found][1], col)


func _draw_path() -> void:
	if path.size() < 2:
		return
	for i in range(1, path.size()):
		draw_dashed_line(cell_center(path[i - 1]["pos"]), cell_center(path[i]["pos"]),
			HudStyle.CYAN, 2.0, 6.0)
	var tip := cell_center(path[-1]["pos"])
	draw_arc(tip, 6.0, 0.0, TAU, 16, HudStyle.CYAN, 2.0, true)


func _draw_bot() -> void:
	var bot := cell_center(survey["pos"])
	# Sonar rings go out from where it last pinged.
	var age := maxf(now - float(survey.get("at", 0.0)), 0.0)
	for k in 3:
		var r := (k + 1) * TILE + fmod(now * 18.0, TILE) * 0.4
		draw_arc(bot, r, 0.0, TAU, 64, Color(HudStyle.CYAN, 0.28 - k * 0.08), 1.0, true)
	var facing := Vector2(DigWorld.DIRS[survey["heading"]])
	var side := facing.orthogonal()
	draw_rect(Rect2(bot - Vector2(12, 10), Vector2(24, 20)), Color("d6dbe6"))
	draw_colored_polygon(PackedVector2Array([bot + facing * 20.0, bot + facing * 11.0 + side * 7.0,
		bot + facing * 11.0 - side * 7.0]), HudStyle.AMBER)
	# Dig-progress ring.
	if live.get("action", "") == "dig":
		draw_arc(bot, 19.0, -PI / 2, -PI / 2 + TAU * clampf(live.get("progress", 0.0), 0.0, 1.0), 40,
			HudStyle.AMBER, 3.0, true)
	if estimate != survey["pos"]:
		var c := cell_center(estimate)
		var r := Rect2(c - Vector2(13, 11), Vector2(26, 22))
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4:
			draw_dashed_line(corners[i], corners[(i + 1) % 4], HudStyle.AMBER, 2.0, 4.0)
	_label(bot + Vector2(-180, 60), "LAST PING %.1fs AGO" % age, "dashed = est. now", HudStyle.AMBER)


## Link strength and the sonar note, beside the HUD's delay block.
func _draw_header() -> void:
	var x := HEADER_X
	_text(Vector2(x, 48), title, 15, HudStyle.TEXT_DIM, "caps")
	var depth: float = live.get("depth", survey["pos"].y * Tuning.DIG_TILE_M)
	var strength := link_strength(depth, survey["shadow_m"])
	_text(Vector2(x, 74), "LINK", 13, HudStyle.TEXT_DIM, "caps")
	draw_rect(Rect2(x + 46, 68, 120, 3), HudStyle.SEGMENT_OFF)
	draw_rect(Rect2(x + 46, 68, 120 * strength, 3), HudStyle.AMBER)
	_text(Vector2(x + 176, 74), "%d%% · weakening with depth" % roundi(strength * 100.0)
		if strength > 0.0 else "the bot can't hear you down there", 13,
		HudStyle.TEXT_DIM if strength > 0.0 else HudStyle.AMBER, "label")
	draw_line(Vector2(x, 88), Vector2(x, 138), HudStyle.CYAN, 2.0)
	_text(Vector2(x + 12, 102), "SONAR PING", 14, HudStyle.CYAN, "caps_bold")
	var next := ping_period - fmod(maxf(now - float(survey.get("at", 0.0)) - Tuning.FEED_DELAY, 0.0), ping_period)
	_text(Vector2(x + 12, 120), "%d new tiles mapped · next ping in %.1fs" % [new_tiles, next], 15,
		HudStyle.TEXT, "label")
	_text(Vector2(x + 12, 137), "No live video underground: you see what the sonar saw.", 12,
		HudStyle.TEXT_DIM, "label")


func _draw_news() -> void:
	if news_head == "":
		return
	var area := news_rect()
	draw_line(area.position, area.position + Vector2(0, area.size.y), _news_color, 2.0)
	_text(area.position + Vector2(12, 18), news_head, 18, _news_color, "caps_bold")
	if _news_sub != "":
		_text(area.position + Vector2(12, 37), _news_sub, 14, HudStyle.TEXT, "label")


func _strata_at(y: int) -> String:
	for band: Dictionary in Tuning.DIG_STRATA:
		if y * Tuning.DIG_TILE_M < float(band["to_m"]):
			return band["kind"]
	return "magma"


## A fixed per-tile variation so rock is not flat.
func _grain(x: int, y: int) -> float:
	return float(posmod(x * 73 + y * 151 + x * y * 31, 11)) / 11.0 * 0.07


func _diamond(c: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.6, 0),
		c + Vector2(0, r), c + Vector2(-r * 0.6, 0)]), color)


func _label(at: Vector2, head: String, sub: String, color: Color) -> void:
	_text(at, head, 15, color, "caps_bold")
	if sub != "":
		_text(at + Vector2(0, 16), sub, 13, HudStyle.TEXT_DIM, "label")


func _text(at: Vector2, text: String, font_size: int, color: Color, kind: String,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var font := HudStyle.font(kind, font_size)
	draw_string_outline(font, at, text, align, width, font_size, 5, HudStyle.SHADOW)
	draw_string(font, at, text, align, width, font_size, color)
