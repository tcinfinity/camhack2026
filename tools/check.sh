#!/bin/sh
# The same checks CI runs: import, tests, headless boot. Fails on any script error.
# Usage: tools/check.sh
cd "$(dirname "$0")/.." || exit 1
G=tools/godot.sh
LOG="${TMPDIR:-/tmp}/last-signal-check.$$.log"
fail=0

run() {
	name="$1"; shift
	echo "== $name"
	"$@" >"$LOG" 2>&1
	code=$?
	cat "$LOG"
	if [ $code -ne 0 ]; then echo "!! $name exited with $code"; fail=1; fi
	if grep -E "SCRIPT ERROR|Parse Error|Failed to load script|ERROR: " "$LOG" >/dev/null; then
		echo "!! $name printed errors"; fail=1
	fi
}

run "import" $G --headless --path . --import
run "tests" $G --headless --path . -s tests/run_tests.gd
run "boot" $G --headless --path . --quit-after 300 -- --demo
rm -f "$LOG"
if [ $fail -ne 0 ]; then echo "CHECK FAILED"; exit 1; fi
echo "CHECK OK"
