extends "res://tests/TestCase.gd"
## Houston and the Solkin never talk over a line still being spoken: the next one
## waits. Only a screen change (stop_voice) or a new page cuts. Stepped by hand.


func after() -> void:
	Audio.stop_voice()


func test_a_second_radio_line_waits_for_the_first() -> void:
	_say("landing_storm")
	_say("landing_relay")
	check_eq(Audio.voice_line(), "radio:landing_storm", "the storm is still being said")
	Audio.advance_voice(_length("landing_storm") - 0.1)
	check_eq(Audio.voice_line(), "radio:landing_storm", "to the end")
	Audio.advance_voice(0.2)
	check_eq(Audio.voice_line(), "radio:landing_relay", "then the next")
	Audio.advance_voice(_length("landing_relay") + 0.1)
	check_eq(Audio.voice_line(), "", "and quiet")


func test_countdown_numbers_still_land_on_their_seconds() -> void:
	_say("launch_e_t5")
	Audio.advance_voice(1.0)
	_say("launch_e_t4")
	check_eq(Audio.voice_line(), "radio:launch_e_t4", "a number's clip is silent after the word")
	_say("launch_e_ignition")
	check_eq(Audio.voice_line(), "radio:launch_e_t4", "but the word itself is not cut")
	Audio.advance_voice(Tuning.VOICE_COUNT_WORD_S + 0.01)
	check_eq(Audio.voice_line(), "radio:launch_e_ignition")


func test_a_screen_change_cuts_and_empties_the_queue() -> void:
	_say("landing_storm")
	_say("landing_relay")
	Audio.stop_voice()
	check_eq(Audio.voice_line(), "")
	Audio.advance_voice(60.0)
	check_eq(Audio.voice_line(), "", "nothing left to say")


func test_the_narrator_is_a_new_screen_and_cuts() -> void:
	_say("landing_storm")
	Audio.voice("", "narrator", "title:intro")
	check_eq(Audio.voice_line(), "title:intro")
	check_eq(Audio.voice_bus(), "Voice")


func test_a_new_teach_page_replaces_the_old_one_only() -> void:
	Audio.voice("", "control", "teach:delay")
	Audio.voice("", "control", "teach:queue")
	check_eq(Audio.voice_line(), "teach:queue", "the page on screen is the one read")
	Audio.stop_voice()
	_say("landing_storm")
	Audio.voice("", "control", "teach:queue")
	check_eq(Audio.voice_line(), "radio:landing_storm", "a radio line is not cut by a page")


func test_each_queued_line_keeps_its_own_bus() -> void:
	_say("landing_storm")
	Audio.voice("", "solkin", "solkin:run_to_the_mine:150")
	check_eq(Audio.voice_bus(), "Comms")
	Audio.advance_voice(_length("landing_storm") + 0.01)
	check_eq(Audio.voice_bus(), "Solkin")


func test_an_unrecorded_line_does_not_cut() -> void:
	_say("landing_storm")
	Audio.voice("never recorded", "control", "radio:no_such")
	check_eq(Audio.voice_line(), "radio:landing_storm")


func _say(line: String) -> void:
	Audio.voice(RadioLines.text(line), "control", "radio:" + line)


func _length(line: String) -> float:
	return (load(VoiceLines.clip(RadioLines.text(line), "radio:" + line)) as AudioStream).get_length()


## The demo's short count leaves room for the pad line before "Five".
func test_the_demo_countdown_lets_the_pad_line_finish() -> void:
	check(Tuning.EARTH_COUNT_DEMO_S - 5.0 >= _length("launch_e_pad"),
			"pad line %.1f s, five at T-5 of %.1f" % [_length("launch_e_pad"), Tuning.EARTH_COUNT_DEMO_S])
