#!/bin/sh
# The whole voice-over routine after dialogue changes: update the manifest,
# record what is missing or stale, import. tools/voice_refs/voices.json says which
# engine speaks for each role; local ones download their model once. Needs uv and
# ffmpeg. One engine for everyone: VOICE_BACKEND=kokoro|qwen|elevenlabs|...
#   tools/voice.sh            # missing and stale lines
#   tools/voice.sh --dry-run  # only say what would be recorded
#   tools/voice.sh --all      # everything (after changing a voice)
#   tools/voice.sh --prune    # also delete clips no line uses
#   tools/voice.sh --audition # sample candidate voices into out/voice-audition2/
cd "$(dirname "$0")/.." || exit 1
tools/godot.sh --headless --path . -s tools/voice_lines.gd || exit 1
status=0
for engine in $(python3 tools/voice_synth.py --engines); do
	export VOICE_ENGINE="$engine"
	if command -v uv >/dev/null 2>&1; then
		uv_args=$(python3 tools/voice_synth.py --uv-args) || exit 1
		eval "uv run --no-project $uv_args python tools/voice_synth.py \"\$@\"" || status=1
	else
		python3 tools/voice_synth.py "$@" || status=1
	fi
done
tools/godot.sh --headless --path . --import >/dev/null || exit 1
exit $status
