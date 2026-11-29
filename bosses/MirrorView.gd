extends EchoView
## The Mirror's rocks, boulders and trenches, drawn like the Hurler's but thrown
## by the boss in the road: no figure on the ridge. Owner: WS-7.

## Where rocks are thrown from.
var thrower := Vector3.ZERO


func update(shown: Dictionary) -> void:
	_shown_d = float(shown.get("distance", 0.0))
	_draw_trenches()
	_body.position = thrower
	if not _hurler.active:
		return
	for id: int in _attacks:
		_draw_attack(_attacks[id])
	_dug.visible = _hurler.shovel.is_dug(Link.now)
	if _dug.visible:
		_place(_dug, float((shown.get("position", Vector3.ZERO) as Vector3).x), _shown_d)
