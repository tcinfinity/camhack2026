#!/bin/sh
# The live pitch, full screen: New Game, then the launch.
# ENTER skips the ascent, TAB skips a section, Shift+TAB goes back. See scenes/PresentMode.gd.
cd "$(dirname "$0")/.." && exec tools/godot.sh --path . --fullscreen -- --present "$@"
