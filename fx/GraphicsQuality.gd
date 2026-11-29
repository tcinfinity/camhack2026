class_name GraphicsQuality
extends Node
## Applies the graphics quality (GraphicsSettings) to every part of the game
## that does not handle it itself, as nodes enter the tree and again whenever
## the look re-applies (GameState.camera_tier_changed, which a quality change
## re-sends). SettingsMenu owns one, so it runs in every scene.
##
## - WorldEnvironments (the hub, the Earth pad and orbit, the cutscene sets, the
##   globe, the splash ...): Low turns off ambient occlusion, bounce light,
##   volumetric fog, SDFGI, SSR and bloom; Medium turns off bounce light and
##   SDFGI; High is each scene as authored; Ultra adds bounce light where the
##   scene uses ambient occlusion and a wide soft halo where it glows.
## - Particles: Low 40 %, Medium 70 %, High 100 %, Ultra 130 % of each emitter's
##   amount. One-shot bursts are left alone (a new amount would replay them).
## - Omni and spot lights cast no shadows on Low.
## - 3D views: mesh LOD threshold (coarser on Low, finer on Ultra); MSAA on the
##   splash, globe and garage views at most 2x on Low.
##
## Scenes keep authoring their own values: each managed property remembers the
## scene's value (its baseline) and what this node last wrote. When the scene
## writes a different value, that becomes the baseline. A scene that rewrites a
## managed property later (the hub on a camera change) calls authored() after,
## since it may write the very value the quality had set. Switching back to
## High restores the scene exactly.
##
## Skipped: anything with meta MANAGED (MarsEnvironment, the Run's dust and air
## already apply the quality with more care), and the camera feeds' own MSAA
## (FeedView), whose low tiers are a look rather than a cost.

const MANAGED := "quality_managed"
const PARTICLES: Array[float] = [0.4, 0.7, 1.0, 1.3]
const MESH_LOD: Array[float] = [4.0, 2.0, 1.0, 0.5]
const ULTRA_HALO := 0.5       # glow level 7 (index 6), where a scene glows
const ULTRA_GLOW_6 := 0.4     # glow level 6 (index 5)
const _BASE := "gq_base"      # meta: property -> the scene's value
const _SET := "gq_set"        # meta: property -> what we last wrote

var _queued := false


func _ready() -> void:
	name = "GraphicsQuality"
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	GameState.camera_tier_changed.connect(_on_look_changed)
	refresh_all.call_deferred()


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_on_look_changed):
		GameState.camera_tier_changed.disconnect(_on_look_changed)


func _on_node_added(node: Node) -> void:
	if node is WorldEnvironment or node is Light3D or node is Viewport \
			or node is GPUParticles3D or node is CPUParticles3D \
			or node is GPUParticles2D or node is CPUParticles2D:
		# Deferred: the scene usually finishes setting a node up after adding it.
		apply_node.call_deferred(node)


## After every listener has re-applied its look (deferred), once per frame.
func _on_look_changed(_tier: int) -> void:
	if not _queued:
		_queued = true
		refresh_all.call_deferred()


## Applies the quality to every node in the tree (including inside SubViewports).
func refresh_all() -> void:
	_queued = false
	if not is_inside_tree():
		return
	var root := get_tree().root
	apply_node(root)
	for n in root.find_children("*", "", true, false):
		apply_node(n)


## Applies the quality to one node if it is a kind this manages. Untyped: a
## deferred call may hand it a node freed in the meantime.
static func apply_node(node: Variant) -> void:
	if not is_instance_valid(node) or not node is Node or (node as Node).has_meta(MANAGED):
		return
	var q := GraphicsSettings.level()
	if node is WorldEnvironment:
		var we := node as WorldEnvironment
		if we.environment != null and not we.has_meta(MANAGED):
			apply_environment(we.environment, q)
	elif node is Light3D:
		if not node is DirectionalLight3D:
			_manage(node, "shadow_enabled", func(base: Variant) -> Variant:
				return false if q == GraphicsSettings.LOW else base)
	elif node is Viewport:
		_apply_viewport(node as Viewport, q)
	elif _is_particles(node):
		if not bool(node.get("one_shot")):
			var k := PARTICLES[q]
			_manage(node, "amount", func(base: Variant) -> Variant:
				return maxi(1, roundi(int(base) * k)))


## Applies quality `q` to `env` on top of the scene's own values.
static func apply_environment(env: Environment, q: int) -> void:
	var low := q == GraphicsSettings.LOW
	var ultra := q == GraphicsSettings.ULTRA
	var plain := func(base: Variant) -> Variant: return false if low else base
	_manage(env, "ssao_enabled", plain)
	_manage(env, "volumetric_fog_enabled", plain)
	_manage(env, "ssr_enabled", plain)
	_manage(env, "sdfgi_enabled", func(base: Variant) -> Variant:
		return base if q >= GraphicsSettings.HIGH else false)
	# Bounce light: off below High, and on Ultra wherever the scene wants AO.
	var wants_ao := bool(_base_of(env, "ssao_enabled"))
	_manage(env, "ssil_enabled", func(base: Variant) -> Variant:
		if ultra:
			return bool(base) or wants_ao
		return base if q == GraphicsSettings.HIGH else false)
	_manage(env, "glow_bloom", func(base: Variant) -> Variant:
		return 0.0 if low else base)
	var glows := env.glow_enabled
	_manage_glow(env, 5, func(base: float) -> float:
		return maxf(base, ULTRA_GLOW_6) if ultra and glows else base)
	_manage_glow(env, 6, func(base: float) -> float:
		return maxf(base, ULTRA_HALO) if ultra and glows else base)


static func _apply_viewport(vp: Viewport, q: int) -> void:
	vp.mesh_lod_threshold = MESH_LOD[q]
	if vp is Window or vp.get_parent() is FeedView:
		return   # the window's own AA is untouched; feeds set theirs by tier
	_manage(vp, "msaa_3d", func(base: Variant) -> Variant:
		return mini(int(base), Viewport.MSAA_2X) if q == GraphicsSettings.LOW else base)


static func _is_particles(node: Node) -> bool:
	return node is GPUParticles3D or node is CPUParticles3D \
		or node is GPUParticles2D or node is CPUParticles2D


## Writes `rule.call(baseline)` to `obj.prop`, keeping the scene's own value as
## the baseline: a value the scene wrote since our last write replaces it.
static func _manage(obj: Object, prop: String, rule: Callable) -> void:
	var base: Variant = _remember(obj, prop, obj.get(prop))
	var want: Variant = rule.call(base)
	if obj.get(prop) != want:
		obj.set(prop, want)
	(obj.get_meta(_SET) as Dictionary)[prop] = want


static func _manage_glow(env: Environment, index: int, rule: Callable) -> void:
	var key := "glow_level_%d" % index
	var base := float(_remember(env, key, env.get_glow_level(index)))
	var want: float = rule.call(base)
	if not is_equal_approx(env.get_glow_level(index), want):
		env.set_glow_level(index, want)
	(env.get_meta(_SET) as Dictionary)[key] = want


## Marks `props` of `obj` as just written by the scene: their current values
## are the scene's own. The quality is applied again on the next refresh.
static func authored(obj: Object, props: Array[String]) -> void:
	if not obj.has_meta(_BASE):
		return   # not seen yet: the first apply takes the values as they are
	for prop in props:
		(obj.get_meta(_BASE) as Dictionary)[prop] = obj.get(prop)
		(obj.get_meta(_SET) as Dictionary).erase(prop)


## The baseline for `key`, updated to `now` if the scene changed it since our
## last write (or this is the first time we see it).
static func _remember(obj: Object, key: String, now: Variant) -> Variant:
	if not obj.has_meta(_BASE):
		obj.set_meta(_BASE, {})
		obj.set_meta(_SET, {})
	var base: Dictionary = obj.get_meta(_BASE)
	var wrote: Dictionary = obj.get_meta(_SET)
	if not base.has(key) or (wrote.has(key) and wrote[key] != now):
		base[key] = now
	return base[key]


## The scene's own value of `prop` (before the quality), or its value now.
static func _base_of(obj: Object, prop: String) -> Variant:
	if obj.has_meta(_BASE) and (obj.get_meta(_BASE) as Dictionary).has(prop):
		return obj.get_meta(_BASE)[prop]
	return obj.get(prop)
