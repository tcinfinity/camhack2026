extends SceneTree
## Updates audio/voice/manifest.json from the game's dialogue (story/
## VoiceSources.gd), keeping the recordings it already lists. Run it through
## tools/voice.sh, which records and imports too.

const VOICE := preload("res://story/VoiceLines.gd")


func _initialize() -> void:
	# autoloads (which LaunchTeach uses) exist from the first frame
	await process_frame
	var sources: GDScript = load("res://story/VoiceSources.gd")
	var path: String = VOICE.MANIFEST
	var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var lines: Array = sources.merge(sources.collect(), old if old is Array else [])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var fa := FileAccess.open(path, FileAccess.WRITE)
	fa.store_string(JSON.stringify(lines, "\t") + "\n")
	fa.close()
	print("voice_lines: %d lines -> %s" % [lines.size(), path])
	quit()
