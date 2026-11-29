#!/bin/sh
# The live pitch, full screen: TAB skips, Shift+TAB goes back. See scenes/PresentMode.gd.
cd "$(dirname "$0")/.." && exec tools/godot.sh --path . --fullscreen -- --present "$@"
