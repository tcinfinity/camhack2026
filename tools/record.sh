#!/bin/sh
# Record the game's lines yourself, in the browser. Your takes go straight into
# audio/voice/ and no voice engine replaces them. Needs uv and ffmpeg.
#   tools/record.sh           # opens http://127.0.0.1:8765; press Finish when done
#   tools/record.sh --port 9000 --no-open
cd "$(dirname "$0")/.." || exit 1
tools/godot.sh --headless --path . -s tools/voice_lines.gd || exit 1
uv run --no-project --with numpy python tools/record_voice.py "$@"
status=$?
echo "importing the new clips..."
tools/godot.sh --headless --path . --import >/dev/null || exit 1
exit $status
