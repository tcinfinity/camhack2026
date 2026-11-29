extends StrikeView
## The interceptor as the chase shows it: StrikeView's countdown chip, launch
## inset and falling missile, with fx/chase's decal on the road in place of its
## marker. The blast and the sounds are ChaseView's (ChaseBlast, ChaseSfx).

## Shallow and low, so the bracket stays off Houston's subtitle as the mark nears.
const CHIP_BOX := Vector3(4.0, 2.0, 0.4)

var _decal: ChaseStrikeMarker
var _total := 1.0
## func() -> float: the road distance the missile is now steering for.
var steer: Callable


func _process(delta: float) -> void:
	super(delta)
	var pending: Array = _interceptor.pending()
	if not pending.is_empty() and steer.is_valid():
		var at: Vector3 = _ground.call(pending[0]["lane"], steer.call()) + Vector3.UP * LIFT
		_missile.position += at - _marker.position
		_marker.position = at
	if is_instance_valid(_decal) and countdown() >= 0.0:
		_decal.set_countdown(countdown(), _total)


func _on_fired(s: Dictionary) -> void:
	super(s)
	HUD.update_track(_track, "INTERCEPTOR", {"size": CHIP_BOX})
	for mesh in _parts:
		mesh.visible = false
	_total = s["shown_at"] - Link.now
	_decal = ChaseStrikeMarker.new(Tuning.RUN_LANE_WIDTH * 0.9, _interceptor.half_m * 2.0)
	_marker.add_child(_decal)


func _on_shown(s: Dictionary, _hit_ids: Array) -> void:
	WeaponShake.of(self).kick("chase_interceptor", _ground.call(s["lane"], s["at"]))
	HUD.untrack(_track)
	_track = -1
	_marker.visible = false
	_missile.visible = false
