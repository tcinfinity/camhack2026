extends "res://tests/TestCase.gd"
## HUD.track bookkeeping (§2): handles, update, untrack, freed nodes, clear.

var _nodes: Array[Node3D] = []


func before() -> void:
	HUD.clear()


func after() -> void:
	HUD.clear()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func _node() -> Node3D:
	var n := Node3D.new()
	tree.root.add_child(n)
	_nodes.append(n)
	return n


func test_track_returns_distinct_handles() -> void:
	var a := HUD.track(_node(), "hazard", "ROCK")
	var b := HUD.track(_node(), "pickup", "ORE")
	check(a != b, "distinct")
	check_eq(HUD._tracker.count(), 2, "two tracks")


func test_untrack_and_unknown_handle_are_safe() -> void:
	var a := HUD.track(_node(), "hazard", "ROCK")
	HUD.untrack(a)
	HUD.untrack(a)
	HUD.untrack(999999)
	check_eq(HUD._tracker.count(), 0, "gone")


func test_update_track_merges_opts() -> void:
	var shadow := _node()
	var h := HUD.track(_node(), "falling_rock", "", {"shadow": shadow, "lane": 2, "impact_at": 5.0})
	HUD.update_track(h, "IMPACT", {"impact_at": 7.0})
	var t: Dictionary = HUD._tracker._tracks[h]
	check_eq(t["label"], "IMPACT", "label")
	check_eq(t["opts"]["lane"], 2, "kept lane")
	check_near(t["opts"]["impact_at"], 7.0, 0.0001, "new impact time")


func test_freed_nodes_untrack_themselves() -> void:
	var n := _node()
	HUD.track(n, "hazard", "ROCK")
	n.free()
	HUD._tracker.advance(0.016)
	check_eq(HUD._tracker.count(), 0, "dropped after the node was freed")


func test_opts_are_copied() -> void:
	var opts := {"edge_arrow": true}
	var h := HUD.track(_node(), "hazard", "ROCK", opts)
	opts["edge_arrow"] = false
	check(HUD._tracker._tracks[h]["opts"]["edge_arrow"], "caller's dictionary is not shared")


func test_clear_drops_tracks() -> void:
	HUD.track(_node(), "hazard", "ROCK")
	HUD.clear()
	check_eq(HUD._tracker.count(), 0, "cleared")
