extends "res://tests/TestCase.gd"
## Loss of signal (§4.9): FeedView freezes, the HUD card shows, program name.

var _feed: FeedView


func before() -> void:
	Link.auto_step = false
	Link.reset(2.0)
	HUD.clear()
	HUD.set_mode("mining")
	_feed = FeedView.new()
	tree.root.add_child(_feed)


func after() -> void:
	_feed.free()
	Link.reset(0.0)
	Link.auto_step = true
	HUD.clear()
	HUD.set_mode("")


func test_feed_freezes_during_blackout_and_resumes() -> void:
	check_eq(_feed.world.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "live before")
	Link.blackout(1.0)
	check_eq(_feed.world.render_target_update_mode, SubViewport.UPDATE_DISABLED, "frozen")
	check_near(_feed._post.get_shader_parameter("lost"), 1.0, 0.0001, "grey + static on")
	for i in 70:
		Link.advance(1.0 / 60.0)
	check_eq(_feed.world.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "live again")
	check_near(_feed._post.get_shader_parameter("lost"), 0.0, 0.0001, "grey + static off")


func test_feed_created_during_blackout_starts_frozen() -> void:
	Link.blackout(5.0)
	var late := FeedView.new()
	tree.root.add_child(late)
	check_eq(late.world.render_target_update_mode, SubViewport.UPDATE_DISABLED, "frozen")
	late.free()


func test_card_names_the_uploaded_program() -> void:
	Link.send({"type": "program", "name": "MINE_LOOP", "program": [], "size_bytes": 10})
	check_eq(HUD._los.program_name, "MINE_LOOP", "from the upload")
	check(HUD._los.uploaded_at >= 0.0, "upload time recorded")
	HUD.set_program_name("OVERRIDE")
	check_eq(HUD._los.program_name, "OVERRIDE", "set_program_name wins")
	HUD.clear()
	check_eq(HUD._los.program_name, "", "clear resets")


func test_card_and_tracker_follow_the_blackout() -> void:
	Link.blackout(1.0)
	HUD._los._process(0.0)
	HUD._process(0.0)
	check(HUD._los.visible, "card shows")
	check(not HUD._tracker.visible, "tracker hides on a frozen frame")
	for i in 70:
		Link.advance(1.0 / 60.0)
	HUD._los._process(0.0)
	HUD._process(0.0)
	check(not HUD._los.visible, "card hides")
	check(HUD._tracker.visible, "tracker back")
