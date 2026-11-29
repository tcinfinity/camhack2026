extends "res://tests/TestCase.gd"
## The whole --demo flow (launch, landing, hub, loadout, surface run, then the
## CB-004 chase and cliffhanger) plays itself (--autoplay) with no errors and
## fits the demo budget. Runs a child Godot with --fixed-fps 60, so
## each frame is exactly 1/60 s of game time but runs as fast as the CPU can;
## Main prints DEMO timing lines and quits at the end card (--soak).

const BUDGET_S := 176.0  # a 3 minute slot, with room for a person and the end card
const FLOOR_S := 140.0  # much shorter would mean a step was lost


func test_demo_flow_plays_itself_within_the_slot() -> void:
	var out: Array = []
	var args := PackedStringArray([
		"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"--", "--demo", "--autoplay", "--soak",
	])
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	var log_text: String = "\n".join(out)
	check_eq(code, 0, "exit code (1 = passed Main.SOAK_LIMIT_S)")
	for bad: String in ["SCRIPT ERROR", "ERROR:", "Parse Error"]:
		check(not log_text.contains(bad), "log has no '%s'" % bad)
	var total := -1.0
	var results := {}
	for line in log_text.split("\n"):
		if line.begins_with("DEMO total game "):
			total = float(line.trim_prefix("DEMO total game ").split(" ")[0])
		elif line.begins_with("DEMO result "):
			var parts := line.trim_prefix("DEMO result ").split(" ", false, 1)
			results[parts[0]] = JSON.parse_string(parts[1])
	# Main/Audio log every voice line, and any that was cut or dropped.
	for line in log_text.split("\n"):
		check(not line.begins_with("VOICE CUT "), line)
	for id: String in ["launch_field", "landing_storm", "landing_relay", "landing_cutoff"]:
		check(log_text.contains("VOICE radio:%s\n" % id), id + " is spoken")
	check(total >= FLOOR_S, "the run reached the end card: %.1f s" % total)
	check(total <= BUDGET_S, "demo game time %.1f s <= %.0f s" % [total, BUDGET_S])
	for id: String in ["launch", "landing", "run", "chase"]:
		var r: Variant = results.get(id)
		check(r is Dictionary and not r.get("skipped", false), "%s completed, not skipped" % id)
	check(not results.has("dig"), "the dig is not on the demo path")
	check(log_text.contains("DEMO step silence "), "the demo ends in The Silence")
	for cut: String in ["card:after_launch", "arrival", "globe", "loadout", "results:run", "results:chase"]:
		check(not log_text.contains("DEMO step %s " % cut), cut + " is cut from the demo")
	check_eq((results.get("chase", {}) as Dictionary).get("reason"), "destroyed", "the autoplay wins the chase")
