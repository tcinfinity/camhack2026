#!/bin/sh
# Runs the pinned Godot (4.7.2). Override with GODOT=/path/to/godot.
if [ -n "$GODOT" ]; then exec "$GODOT" "$@"; fi
#PINNED="$HOME/Applications/Godot-4.7.2.app/Contents/MacOS/Godot"
PINNED="$HOME/Downloads/Godot.app/Contents/MacOS/Godot"
if [ -x "$PINNED" ]; then exec "$PINNED" "$@"; fi
if command -v godot >/dev/null 2>&1; then exec godot "$@"; fi
exec /Applications/Godot.app/Contents/MacOS/Godot "$@"
