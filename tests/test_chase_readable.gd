extends "res://tests/TestCase.gd"
## The chase reads at a glance: the Echo stands out, its copies are see-through
## versions of it, a strike throws up a column, and only the centre of the screen
## gives instructions, one at a time.

const DT := 1.0 / 60.0
const Chase := preload("res://missions/chase/Chase.gd")
const EchoLook := preload("res://missions/chase/EchoLook.gd")
const StrikeColumn := preload("res://missions/chase/ChaseStrikeColumn.gd")


func before() -> void:
	Link.auto_step = false
	Chase.taught = false


func after() -> void:
	Link.reset(0.0)
	Link.auto_step = true


func _start() -> Mission:
	var chase: Mission = load("res://missions/chase/Chase.tscn").instantiate()
	chase.variant = "pursuit"
	tree.root.add_child(chase)
	chase.interceptor.auto_step = false
	chase.set_process(false)
	chase.set_physics_process(false)
	chase.rules.hazards.clear()
	return chase


func _tick(chase: Mission) -> void:
	Link.advance(DT)
	chase._physics_process(DT)
	chase.interceptor.advance()
	chase._process(DT)


func _hints() -> String:
	return HUD._queue._hints.text


func _meshes(node: Node) -> Array:
	return node.find_children("*", "MeshInstance3D", true, false).filter(
		func(m: MeshInstance3D) -> bool: return m.skin != null or m.get_parent() is Skeleton3D)


func test_only_the_centre_prompt_instructs_and_only_one_at_a_time() -> void:
	var chase := _start()
	var prompted := 0
	var sped := 0
	var taught := 0
	for i in roundi(24.0 / DT):
		_tick(chase)
		if i == roundi(10.0 / DT):
			chase.interceptor.strike(1)
		var main: bool = chase.prompt.visible and chase.prompt.title != ""
		var speed: bool = chase.speed_prompt.visible and chase.speed_prompt.title != ""
		prompted += int(main)
		sped += int(speed)
		check(not (main and speed), "two prompts at once")
		if HUD.is_teaching():
			taught += 1
			check(not main and not speed, "a prompt behind the teach card")
			HUD._teach.proceed()
		elif main or speed:
			check_eq(_hints(), "", "key list beside a prompt")
		check_eq(HUD._objective._text.text, "", "the objective repeats the instruction")
		check(not "\n" in _hints(), "advice under the key list")
		if not failures.is_empty():
			break
	check(prompted > 0 and sped > 0 and taught > 0, "%d %d %d" % [prompted, sped, taught])
	chase.free()


func test_the_teach_line_is_short() -> void:
	var line: String = StoryText.text("radio", "chase_teach")
	check(line.split(" ", false).size() <= 14, line)
	check("1" in line and "2" in line and "3" in line, line)


func test_the_echo_is_rim_lit_and_its_copies_are_see_through_echoes() -> void:
	var real: Pursuer = load("res://art/enemies/pursuer.tscn").instantiate()
	var fake: Pursuer = load("res://art/enemies/pursuer.tscn").instantiate()
	tree.root.add_child(real)
	tree.root.add_child(fake)
	EchoLook.real(real)
	EchoLook.copy(fake, 3)
	check(not _meshes(real).is_empty(), "no meshes found")
	for m: MeshInstance3D in _meshes(real):
		check(m.material_overlay != null, "no rim on the Echo")
	for m: MeshInstance3D in _meshes(fake):
		check(m.material_overlay == null, "a copy has the real one's rim")
		for i in m.mesh.get_surface_count():
			var mat := m.get_surface_override_material(i) as ShaderMaterial
			check(mat != null and mat.shader == EchoLook.COPY, "surface %d not a copy" % i)
	# On Mk I a copy cannot be told from the real one (CB-003 §6.2).
	EchoLook.copy(fake, 1)
	for m: MeshInstance3D in _meshes(fake):
		check(m.material_overlay != null, "Mk I: the copy should look real")
		for i in m.mesh.get_surface_count():
			var mat := m.get_surface_override_material(i) as ShaderMaterial
			check(mat == null or mat.shader != EchoLook.COPY, "Mk I: still see-through")
	real.free()
	fake.free()


func test_a_strike_throws_up_a_column() -> void:
	var chase := _start()
	_tick(chase)
	var view: Node = chase._view
	view.strike_landed(1, 40.0, false, false)
	var columns: Array = view.feed.world.get_children().filter(
		func(n: Node) -> bool: return is_instance_of(n, StrikeColumn))
	check_eq(columns.size(), 1, "columns")
	if columns.size() == 1:
		var column: Node3D = columns[0]
		column.set_progress(0.4)
		check(column.top() > 6.0, "only %.1f m tall" % column.top())
		check(column.position.is_equal_approx(view.on_road(1, 40.0)), "off the marked lane")
	chase.free()
