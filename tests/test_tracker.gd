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



# --- issue #45 findings 4 and 5 ---------------------------------------------------

func _letterboxed_feed() -> FeedView:
	var feed := FeedView.new()
	tree.root.add_child(feed)
	feed.set_anchors_preset(Control.PRESET_TOP_LEFT)
	feed.position = Vector2.ZERO
	feed.size = Vector2(1600, 1000)  # a 16:10 window: feed rect y 50..950
	var cam := Camera3D.new()
	feed.world.add_child(cam)
	cam.current = true
	return feed


func test_letterbox_bars_are_not_on_screen() -> void:
	var feed := _letterboxed_feed()
	var in_bar := Node3D.new()
	feed.world.add_child(in_bar)
	in_bar.position = Vector3(0, 8.2, -10)  # projects into the top bar, y about 19
	var centre := Node3D.new()
	feed.world.add_child(centre)
	centre.position = Vector3(0, 0, -10)
	var small := {"size": Vector3(0.1, 0.1, 0.1), "edge_arrow": true}
	var h_bar := HUD.track(in_bar, "hazard", "BAR", small)
	var h_mid := HUD.track(centre, "hazard", "MID", small)
	var tr = HUD._tracker
	tr._fit_to_feed()
	check_eq(tr._frame(), Rect2(0, 50, 1600, 900), "tracker sits on the feed rect")
	check(tr.feed.project(in_bar.global_position).y < 50.0, "test object really projects into the bar")
	check(not tr._on_screen(tr._tracks[h_bar]), "in the letterbox bar = off screen")
	check(tr._off_frame_ahead(in_bar), "so it gets an edge arrow")
	check(tr._on_screen(tr._tracks[h_mid]), "centre of the feed = on screen")
	feed.free()


func test_old_feed_leaving_does_not_unregister_the_new_one() -> void:
	var old := FeedView.new()
	tree.root.add_child(old)
	var fresh := FeedView.new()
	tree.root.add_child(fresh)  # the next mission's feed registers itself
	old.free()                  # the old one's _exit_tree runs last
	check(HUD._feed == fresh, "HUD keeps the new feed")
	fresh.free()
	check(HUD._feed == null, "the registered feed clears itself")


## PR #74 findings 5 and 6: label stacks keep off each other, their targets and
## the right edge.
func test_labels_keep_off_targets_each_other_and_the_edge() -> void:
	var frame := Rect2(0.0, 0.0, 1600.0, 900.0)
	var a := Rect2(780.0, 400.0, 30.0, 30.0)
	var b := Rect2(790.0, 420.0, 30.0, 30.0)   # a second lava bomb right next to the first
	var edge := Rect2(1480.0, 300.0, 40.0, 40.0)  # near the right edge
	var labels: Array[Dictionary] = []
	for box: Rect2 in [a, b, edge]:
		labels.append({"box": box, "text": "LAVA BOMB · LANE 1".split(" · ")[0], "sub": "0.8s", "sub_size": 26,
				"color": HudStyle.RED, "alpha": 1.0})
	var occupied: Array[Rect2] = [a.grow(4.0), b.grow(4.0), edge.grow(4.0)]
	var placed = HUD._tracker.layout_labels(labels, occupied, frame)
	for i in placed.size():
		var r: Rect2 = placed[i]["rect"]
		for box: Rect2 in [a, b, edge]:
			check(not r.intersects(box), "label %d clear of every target" % i)
		for j in range(i + 1, placed.size()):
			check(not r.intersects(placed[j]["rect"]), "labels %d and %d do not overlap" % [i, j])
		check(r.end.x <= frame.end.x - HudStyle.INSET, "label %d ends before the right inset" % i)
	check(placed[2]["left"], "the label near the right edge flips left")

