class_name VoiceLines
extends RefCounted
## Where the recorded voice-over of a line lives. Clips are found by their text,
## so dialogue keeps its plain strings and a changed line is silent until it is
## recorded again (tools/voice_lines.gd, tools/voice_synth.py; tests/test_voice.gd
## checks every line has a clip).

const DIR := "res://audio/voice/"
## The intro title card's line (scenes/Intro.gd).
const INTRO_LINE := "Earth sends. Mars answers. Late."


## res:// path of the clip for `text` (it may not exist).
static func path(text: String) -> String:
	return DIR + text.strip_edges().sha256_text().left(12) + ".mp3"


static func has(text: String) -> bool:
	return text.strip_edges() != "" and ResourceLoader.exists(path(text))
