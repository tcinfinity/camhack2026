#!/bin/sh
# Runs the pinned Godot (4.6.1). Override with GODOT=/path/to/godot.
if [ -n "$GODOT" ]; then exec "$GODOT" "$@"; fi
if command -v godot >/dev/null 2>&1; then exec godot "$@"; fi
exec /Applications/Godot.app/Contents/MacOS/Godot "$@"
