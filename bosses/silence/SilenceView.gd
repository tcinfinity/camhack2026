extends Node3D
## Draws The Silence as Earth sees it: the jammer and what it throws (live, like
## the Run's falling rocks), the shield nodes, the copies and the bare core.
## Owner: final boss. The mission calls on_event() and update() each frame.
##
## Graphics quality (set_quality, from BossLook): Low draws the glow alone;
## Medium lets the jammer light the road violet and the bare core light it
## cyan; High lights the front node too and reaches further; Ultra brightens
## the seams and lets the jammer's light cast shadows. The copies get no light
## (the real one would stand out by it).

const Fight := preload("res://bosses/silence/SilenceFight.gd")
const Ghost := preload("res://bosses/Ghost.gd")
const Shockwave := preload("res://bosses/silence/SilenceShockwave.gd")
const ROVER := preload("res://art/rover.tscn")
const SHADOW := preload("res://art/shadow.tscn")

const VIOLET := Color("b45cff")
const CYAN := Color("7ff6ff")
const OBSIDIAN := Color("140c1e")
const LAVA := Color("ff7a24")
const WARN := Color("ff3b1f")
const BOSS_AHEAD_M := 46.0     # nearer than the heat haze, which would tear it
const NODE_HEIGHT := 2.2
const BOULDER_MPS := 18.0      # how fast boulders and waves come at the rover
const WAVE_MPS := 24.0
const FLOOD_FAR_M := 52.0      # a flood wells up this far ahead ...
const FLOOD_M := 60.0          # ... and runs this far back, past the rover
const ARC_M := 9.0
const LANE_W := Tuning.RUN_LANE_WIDTH

var fight: Fight
var boss := Node3D.new()
## func(distance) -> Vector3: where eruptions throw from.
var crater: Callable
var core_mark := Node3D.new()  # what the HUD brackets as the target
var wave := Shockwave.new()    # the ground heaving; give it the ground material

var _strikes: Array[Dictionary] = []   # {s, node, ground, track, from}
var _nodes: Array[Node3D] = []
var _copies: Array[Node3D] = []
var _ghost_rover: Node3D
var _mark: Node3D
var _core: Node3D
var _mark_track := -1
var _core_track := -1
var _node_track := -1
## One world tag for what lands next (the HUD weapons bar and banners say the rest).
var _threat_track := -1
var _threat := {}
var _spin := 0.0
var _boss_light := OmniLight3D.new()
var _node_light := OmniLight3D.new()
var _core_light := OmniLight3D.new()
var _seams: Array[StandardMaterial3D] = []   # the jammer's own (not the copies')
## Per quality, Low .. Ultra: [jammer light energy, its range, node and core
## light energy, seam glow].
const LIGHTS: Array = [[0.0, 0.0, 0.0, 2.0], [2.5, 32.0, 1.5, 2.0], [3.0, 40.0, 2.0, 2.4],
	[3.6, 48.0, 2.6, 3.0]]


func setup(the_fight: Fight) -> void:
	fight = the_fight
	add_child(wave)
	add_child(boss)
	_build_boss(boss, 1.25)
	for mi in boss.find_children("*", "MeshInstance3D", true, false):
		var mat := (mi as MeshInstance3D).material_override as StandardMaterial3D
		var seam := mat != null and mat.albedo_color == VIOLET \
				and is_equal_approx(mat.emission_energy_multiplier, 2.0)   # the seams, not the eye
		if seam and not mat in _seams:
			_seams.append(mat)
	_light(_boss_light, VIOLET, Vector3(0.0, 8.0, 4.0))
	boss.add_child(_boss_light)
	for i in Tuning.SILENCE_NODES:
		var node := Node3D.new()
		node.add_child(ArtKit.part(ArtKit.sphere(0.8, 1.6, 12), _glow(VIOLET, 0.9)))
		node.add_child(ArtKit.part(ArtKit.cylinder(1.2, 0.18, 16), _glow(CYAN, 1.2)))
		add_child(node)
		_nodes.append(node)
	for i in Tuning.RUN_LANES:
		var copy := Node3D.new()
		_build_boss(copy, 0.34)
		copy.visible = false
		add_child(copy)
		_copies.append(copy)
	_ghost_rover = ROVER.instantiate()
	_ghost_rover.visible = false
	add_child(_ghost_rover)
	_mark = _diamond(CYAN, 0.7)
	_mark.visible = false
	add_child(_mark)
	_core = _diamond(CYAN, 1.5)
	_core.visible = false
	_core.add_child(core_mark)
	add_child(_core)
	_light(_node_light, CYAN, Vector3.ZERO)
	_nodes[0].add_child(_node_light)
	_light(_core_light, CYAN, Vector3.ZERO)
	_core.add_child(_core_light)
	set_quality(GraphicsSettings.level())


## The lights and glow for graphics quality `q`; safe to repeat.
func set_quality(q: int) -> void:
	var look: Array = LIGHTS[clampi(q, 0, LIGHTS.size() - 1)]
	wave.set_quality(q)
	_boss_light.light_energy = look[0]
	_boss_light.omni_range = maxf(look[1], 0.1)
	_boss_light.visible = float(look[0]) > 0.0
	_boss_light.shadow_enabled = q == GraphicsSettings.ULTRA
	_node_light.light_energy = look[2]
	_node_light.visible = q >= GraphicsSettings.HIGH
	_core_light.light_energy = float(look[2]) * 1.5
	_core_light.visible = q >= GraphicsSettings.MEDIUM
	for mat in _seams:
		mat.emission_energy_multiplier = look[3]


func _light(light: OmniLight3D, colour: Color, at: Vector3) -> void:
	light.light_color = colour
	light.omni_range = 12.0
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.position = at
	light.set_meta(GraphicsQuality.MANAGED, true)   # set_quality does it


## The fight's events that change the picture: new volleys.
func on_event(e: Dictionary) -> void:
	if e["type"] != "warn":
		if e["type"] == "phase" or e["type"] == "over":
			_clear_strikes()
		return
	for s: Dictionary in e["volley"]["strikes"]:
		_strikes.append(_make_strike(s, float(e["volley"]["warned_at"])))


func update(shown: Dictionary, delta: float) -> void:
	var d := float(shown["distance"])
	var seen := Link.now - Tuning.FEED_DELAY
	_spin += delta
	var phase: int = shown["phase"]
	var over: bool = shown["over"]
	boss.position = Vector3(sin(_spin * 0.4) * 2.0, 0.0, -d - BOSS_AHEAD_M)
	boss.visible = phase != Fight.STATIC and not (over and shown["won"])
	_draw_nodes(shown, d, seen)
	_draw_copies(phase == Fight.STATIC and not over, d, seen)
	_draw_core(phase == Fight.SYNC and not over, d, seen)
	var speed := float(shown["speed"])
	wave.update(d, speed, seen)
	for a in _strikes.duplicate():
		var s: Dictionary = a["s"]
		var cleared: bool = s["done"] and Link.now < s["t"]
		if cleared or seen > float(s["until"]) + 0.15:
			_drop(a)
		else:
			_draw_strike(a, d, speed, maxf(float(s["t"]) - seen, 0.0), seen)
	_tag_threat()


## Tags the strike that lands soonest; the others go untagged.
func _tag_threat() -> void:
	var best := {}
	for a in _strikes:
		if float(a.get("left", -1.0)) >= 0.0 and (best.is_empty() or a["left"] < best["left"]):
			best = a
	if best.is_empty() or not is_same(best, _threat):
		HUD.untrack(_threat_track)
		_threat_track = -1
		_threat = best
		if not best.is_empty():
			_threat_track = HUD.track(best["target"], "hazard", best["text"], {"size": best["box"]})
	elif _threat_track >= 0:
		HUD.update_track(_threat_track, best["text"])


## The strike the world tag is on, or {}.
func tagged_threat() -> Dictionary:
	return _threat


## Where a lane is, `ahead` metres in front of the drawn rover at `d`.
func spot(lane: int, d: float, ahead := 0.0, height := 0.2) -> Vector3:
	return Vector3(RunRover.lane_x(lane), height, -(d + ahead))


func _exit_tree() -> void:
	_clear_strikes()
	HUD.untrack(_mark_track)
	HUD.untrack(_core_track)
	HUD.untrack(_node_track)
	HUD.untrack(_threat_track)


# --- Warm-up (SilenceWarm) ---------------------------------------------------

## One of each thing thrown or left behind, side by side round the origin.
func samples() -> Array[Node3D]:
	var splash := LavaSpray.splash(1.0)
	splash.emitting = true
	var puddle := LavaSheet.puddle(null, 0.0, 0.0, LANE_W * 0.5 - 0.4, 1.4, "hell")
	puddle.run(Link.now, Link.now, Link.now + 60.0)
	var flood := LavaSheet.channel(LANE_W * 0.5 - LavaSheet.MARGIN_M, 8.0, 8.0, "hell")
	flood.name = "Flood"   # posed once it is in the tree (SilenceWarm)
	var out: Array[Node3D] = [_lava_rock(0.95, 9), LavaSpray.smoke(1.3), splash, puddle, flood,
		_ring(WARN), _stripe(LAVA, 6.0, 0.3), _curtain()]
	for i in out.size():
		out[i].position = Vector3((i % 3 - 1) * LANE_W, 0.3, -2.0 * (i / 3))
	return out


## The view's own parts that only a later phase shows.
func hidden_parts() -> Array[Node3D]:
	var all: Array[Node3D] = [_ghost_rover, _mark, _core]
	all.append_array(_copies)
	return all.filter(func(n: Node3D) -> bool: return not n.visible)


# --- The jammer --------------------------------------------------------------

## A cluster of black Lumenite shards with violet fire in the seams.
func _build_boss(root: Node3D, size: float) -> void:
	var shard := ArtKit.material(OBSIDIAN, 0.25, 0.6, 0.0, 0.8)
	var seam := _glow(VIOLET, 2.0)
	for spec: Array in [[0.0, 15.0, 2.6, 0.0], [-3.4, 10.0, 1.8, 0.32], [3.4, 11.0, 1.8, -0.3],
			[-5.6, 6.0, 1.2, 0.62], [5.4, 7.0, 1.3, -0.58], [1.4, 8.0, 1.0, -0.14]]:
		var h: float = spec[1] * size
		var piece := ArtKit.part(ArtKit.cone(spec[2] * size, 0.05, h, 5), shard,
				Vector3(spec[0] * size, h * 0.5, 0.0))
		piece.rotation.z = spec[3]
		root.add_child(piece)
		piece.add_child(ArtKit.part(ArtKit.cone(spec[2] * size * 0.35, 0.02, h * 1.02, 4), seam,
				Vector3(0.0, 0.0, spec[2] * size * 0.62)))
	root.add_child(ArtKit.part(ArtKit.sphere(1.5 * size, 3.0 * size, 10), _glow(VIOLET, 3.0),
			Vector3(0.0, 6.0 * size, 2.0 * size)))


## The front node hangs over its lane; the rest circle the jammer.
func _draw_nodes(shown: Dictionary, d: float, seen: float) -> void:
	var left: int = shown["nodes"]
	var bombarding: bool = shown["phase"] == Fight.BOMBARDMENT and not shown["over"]
	for i in _nodes.size():
		var node := _nodes[i]
		node.visible = bombarding and i < left
		if not node.visible:
			continue
		if i == 0:
			var k := smoothstep(0.0, Tuning.SILENCE_NODE_SLIDE_S,
					fposmod(seen, Tuning.SILENCE_NODE_BEAT_S))
			var from := spot(fight.node_lane(seen - Tuning.SILENCE_NODE_BEAT_S), d,
					Fight.AHEAD_M, NODE_HEIGHT)
			node.position = from.lerp(spot(fight.node_lane(seen), d, Fight.AHEAD_M, NODE_HEIGHT), k)
		else:
			var turn := _spin * 0.8 + TAU * i / maxi(left - 1, 1)
			node.position = boss.position + Vector3(cos(turn) * 6.5, 8.0 + sin(turn) * 3.0, 2.0)
		node.rotation.y = _spin * 2.0
	_node_track = _tracked(_node_track, _nodes[0] if bombarding and left > 0 else null,
			"FRONT NODE · %d LEFT" % left, Vector3(2.4, 2.4, 2.4))


func _draw_copies(on: bool, d: float, seen: float) -> void:
	var form := fight.formation(fight.static_cycle(seen)) if on else {}
	for lane in _copies.size():
		var copy := _copies[lane]
		copy.visible = on
		if not on:
			continue
		var hover := 0.4 + 0.2 * sin(_spin * 3.0 + lane)
		copy.position = spot(lane, d, Fight.AHEAD_M, hover)
		copy.scale = Vector3(0.62, 1.0, 0.62)   # slim enough to stand one to a lane
		Ghost.apply(copy, 0 if lane == form["real"] else GameState.camera_tier)
	_ghost_rover.visible = on
	if on:
		_ghost_rover.position = spot(form["rover_ghost"], d, 3.0, 0.0)
		Ghost.apply(_ghost_rover, GameState.camera_tier)
	var marked := fight.marked_lane(seen) if on else -1
	_mark.visible = marked >= 0
	if _mark.visible:
		_mark.position = spot(marked, d, Fight.AHEAD_M, 6.6)
		_mark.rotation.y = _spin * 2.0
	_mark_track = _tracked(_mark_track, _mark if _mark.visible else null, "SOLKIN MARK",
			Vector3(1.6, 1.8, 1.6))


func _draw_core(on: bool, d: float, seen: float) -> void:
	_core.visible = on
	if on:
		var k := smoothstep(0.0, Tuning.SILENCE_CORE_SLIDE_S,
				fposmod(seen - fight.phase_started, Tuning.SILENCE_CORE_BEAT_S))
		var from := spot(fight.core_lane(seen - Tuning.SILENCE_CORE_BEAT_S), d, Fight.AHEAD_M * 0.7, 2.0)
		_core.position = from.lerp(spot(fight.core_lane(seen), d, Fight.AHEAD_M * 0.7, 2.0), k)
		_core.rotation.y = _spin * 3.0
	_core_track = _tracked(_core_track, core_mark if on else null, "BARE CORE · E", Vector3(2.6, 3.0, 2.0))


# --- What it throws ----------------------------------------------------------

func _make_strike(s: Dictionary, warned_at: float) -> Dictionary:
	var node := Node3D.new()
	var ground: Node3D = null
	var kind: String = s["kind"]
	var label := ""
	var box := Vector3(2.4, 2.4, 2.4)
	match kind:
		"rock", "bomb":
			node.add_child(_lava_rock(0.95 if kind == "rock" else 0.8, 9))
			node.add_child(LavaSpray.smoke(1.3))
			ground = _ring(WARN)
			label = "ROCK" if kind == "rock" else "BOMB"
		"boulder":
			node.add_child(_lava_rock(1.35, 16))
			ground = _stripe(WARN, 30.0, 0.14)
			label = "BOULDER"
		"wave":
			wave.start(float(s["t"]))   # the ground itself; the node is only the HUD's mark
			label = "SHOCKWAVE"
			box = Vector3(LANE_W * 3.0, 1.4, 1.0)
		"flood":
			node = LavaSheet.channel(LANE_W * 0.5 - LavaSheet.MARGIN_M, FLOOD_FAR_M, FLOOD_M, "hell")
			ground = _stripe(LAVA, 60.0, 0.3)
			label = "LAVA FLOOD"
			box = Vector3(LANE_W, 0.6, 6.0)
		"deaf":
			node.add_child(_curtain())
			ground = _stripe(VIOLET, 40.0, 0.4)
			label = "DEAD LANE"
			box = Vector3(LANE_W, 3.0, 2.0)
	add_child(node)
	if ground != null:
		add_child(ground)
	var target := ground if kind in ["rock", "bomb"] else node
	return {"s": s, "node": node, "ground": ground, "target": target, "box": box, "label": label,
		"left": -1.0, "text": label,
		"warned_at": warned_at, "from": Vector3.ZERO}


func _draw_strike(a: Dictionary, d: float, speed: float, left: float, seen: float) -> void:
	var s: Dictionary = a["s"]
	var node: Node3D = a["node"]
	var ground: Node3D = a["ground"]
	var lane := maxi(int(s["lane"]), 0)
	var text: String = a["label"]
	match s["kind"]:
		"rock", "bomb":
			var hit := spot(lane, d, speed * left)
			ground.position = hit
			ground.scale = Vector3.ONE * (1.0 + 0.8 * clampf(left / 3.0, 0.0, 1.0))
			if a["from"] == Vector3.ZERO:
				var thrown_from: Vector3 = boss.position + Vector3(0.0, 8.0, 0.0) \
						if s["kind"] == "rock" else crater.call(d)
				a["from"] = thrown_from - Vector3(0.0, 0.0, -d)   # relative to the rover
			var k := 1.0 - clampf(left / maxf(float(s["t"]) - float(a["warned_at"]), 0.1), 0.0, 1.0)
			var start: Vector3 = a["from"] + Vector3(0.0, 0.0, -d)
			node.position = start.lerp(hit + Vector3.UP * 0.8, k) + Vector3.UP * (4.0 * ARC_M * k * (1.0 - k))
			node.rotation = Vector3(k * 7.0, k * 4.0, 0.0)
			node.visible = left > 0.0
			if left <= 0.0 and not a.has("landed"):
				a["landed"] = true
				_land(hit)
		"boulder":
			node.position = spot(lane, d, BOULDER_MPS * left, 1.35)
			node.rotation.x = left * BOULDER_MPS / 1.35
			node.visible = BOULDER_MPS * left < BOSS_AHEAD_M
			ground.position = spot(lane, d, 13.0, 0.12)
		"wave":
			node.position = spot(1, d, WAVE_MPS * left, 0.0)
			node.visible = WAVE_MPS * left < BOSS_AHEAD_M
		"flood":
			var until := float(s["until"])
			# it keeps pace with the rover while live; spent, it stays put and cools
			if seen < until:
				node.position = spot(lane, d, 0.0, 0.04)
			(node as LavaSheet).pose(FLOOD_M * LavaSheet.front_at(seen, a["warned_at"], s["t"]),
					LavaSheet.heat_at(seen, until))
			ground.position = spot(lane, d, 12.0, 0.36)   # the warning stays above the lava
			ground.visible = seen < float(s["t"]) and fmod(seen * 4.0, 1.0) < 0.6
			if seen >= until:
				a["left"] = -1.0
				return
			if seen >= float(s["t"]):
				left = until - seen
				text += " · CLEARS"
		"deaf":
			var on: bool = seen >= float(s["t"])
			node.position = spot(lane, d, 4.0, 0.16)
			node.visible = on
			ground.position = spot(lane, d, 12.0, 0.12)
			ground.visible = not on and fmod(seen * 4.0, 1.0) < 0.6
			if on:
				left = maxf(float(s["until"]) - seen, 0.0)
				text += " · CLEARS"
	var where := "" if s["lane"] < 0 else " · LANE %d" % (lane + 1)
	a["left"] = left
	a["text"] = "%s%s · %.1f s" % [text, where, left]


## A rock comes down: a splash, and a puddle that is black again at once (the
## rules hurt only at the moment it lands).
func _land(at: Vector3) -> void:
	var splash := LavaSpray.splash(1.0)
	splash.position = at + Vector3.UP * 0.2
	splash.emitting = true
	var puddle := LavaSheet.puddle(null, 0.0, 0.0, LANE_W * 0.5 - 0.4, 1.4, "hell")
	puddle.position = at
	puddle.run(Link.now, Link.now, Link.now + 0.2)
	for node: Node3D in [splash, puddle]:
		add_child(node)
		var life := node.create_tween()
		life.tween_interval(Tuning.LAVA_COOL_S + 0.6)
		life.tween_callback(node.queue_free)


func _drop(a: Dictionary) -> void:
	if is_same(a, _threat):
		HUD.untrack(_threat_track)
		_threat_track = -1
		_threat = {}
	a["node"].queue_free()
	if a["ground"] != null:
		a["ground"].queue_free()
	_strikes.erase(a)


func _clear_strikes() -> void:
	wave.cancel(Link.now - Tuning.FEED_DELAY)
	for a in _strikes.duplicate():
		_drop(a)


func _tracked(handle: int, node: Node3D, label: String, box: Vector3) -> int:
	if node == null:
		HUD.untrack(handle)
		return -1
	if handle < 0:
		return HUD.track(node, "info", label, {"size": box})
	HUD.update_track(handle, label)
	return handle


# --- Shapes ------------------------------------------------------------------

func _glow(colour: Color, energy: float) -> StandardMaterial3D:
	return ArtKit.material(colour, 0.5, 0.0, energy)


func _lava_rock(radius: float, knots: int) -> Node3D:
	return LavaRock.new(radius, knots)


func _flat(colour: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(colour, alpha)
	return m


func _ring(colour: Color) -> Node3D:
	var root := Node3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.12   # a thin line (a third of the old ring) with a soft halo
	torus.outer_radius = 1.22
	root.add_child(ArtKit.part(torus, _flat(colour, 0.95), Vector3.UP * 0.1))
	root.add_child(ArtKit.part(ArtKit.cylinder(1.12, 0.04, 20), _flat(colour, 0.12), Vector3.UP * 0.08))
	return root


func _stripe(colour: Color, length: float, alpha: float) -> Node3D:
	# A faint wash of the lane, edged by two thin lines.
	var box := BoxMesh.new()
	box.size = Vector3(LANE_W * 0.85, 0.04, length)
	var root := Node3D.new()
	root.add_child(ArtKit.part(box, _flat(colour, alpha * 0.35), Vector3.UP * 0.1))
	for side: float in [-0.5, 0.5]:
		var edge := BoxMesh.new()
		edge.size = Vector3(0.06, 0.05, length)
		root.add_child(ArtKit.part(edge, _flat(colour, 0.85), Vector3(side * LANE_W * 0.85, 0.12, 0.0)))
	return root


## The jammer's static over a lane: thin violet slats standing in the road.
func _curtain() -> Node3D:
	var root := Node3D.new()
	for i in 9:
		var quad := QuadMesh.new()
		quad.size = Vector2(LANE_W * 0.85, 0.12 + (i % 3) * 0.1)
		root.add_child(ArtKit.part(quad, _flat(VIOLET, 0.55), Vector3(0.0, 0.35 + i * 0.36, 0.0)))
		var post := BoxMesh.new()
		post.size = Vector3(0.08, 3.4, 0.08)
		if i < 2:
			root.add_child(ArtKit.part(post, _glow(VIOLET, 2.0),
					Vector3(LANE_W * (0.43 if i == 0 else -0.43), 1.7, 0.0)))
	return root


func _diamond(colour: Color, size: float) -> Node3D:
	var root := Node3D.new()
	var mat := _glow(colour, 3.0)
	for flip: float in [0.0, PI]:
		var half := PrismMesh.new()
		half.size = Vector3(size, size, size)
		var part := ArtKit.part(half, mat, Vector3(0.0, size * (0.5 if flip == 0.0 else -0.5), 0.0))
		part.rotation.z = flip
		root.add_child(part)
	return root
