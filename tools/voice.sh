#!/bin/sh
# The whole voice-over routine after dialogue changes: update the manifest,
# record what is missing or stale, import. The default engine (Kokoro) runs on this
# machine; it downloads its model once. Needs uv and ffmpeg.
# Another engine: VOICE_BACKEND=edge|chatterbox|elevenlabs (voice_backends.py).
#   tools/voice.sh            # missing and stale lines
#   tools/voice.sh --dry-run  # only say what would be recorded
#   tools/voice.sh --all      # everything (after changing a voice)
#   tools/voice.sh --prune    # also delete clips no line uses
#   tools/voice.sh --audition # sample candidate voices into out/voice-audition2/
cd "$(dirname "$0")/.." || exit 1
tools/godot.sh --headless --path . -s tools/voice_lines.gd || exit 1
if command -v uv >/dev/null 2>&1; then
	uv_args=$(python3 tools/voice_synth.py --uv-args) || exit 1
	eval "uv run --no-project $uv_args python tools/voice_synth.py \"\$@\""
else
	python3 tools/voice_synth.py "$@"
fi
status=$?
tools/godot.sh --headless --path . --import >/dev/null || exit 1
exit $status
