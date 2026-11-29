#!/bin/sh
# Records the game and rebuilds the README's clips in docs/media/.
# The trailer is made by hand (docs/media/trailer.mp4); this leaves it alone.
# Usage: tools/media.sh          (records, then cuts; about 10 minutes, windows open)
#        tools/media.sh --cut    (re-cut the last recordings only)
#        tools/media.sh --sites  (records and cuts the per-site clips only)
# Needs ffmpeg with libwebp. The cut times below are
# seconds into each recording: check them after a mission's pacing changes.
set -e
cd "$(dirname "$0")/.."
rec=out/media
out=docs/media
mkdir -p "$rec" "$out"

record() { # name, frames at 30 fps, godot args...
	name=$1 frames=$2
	shift 2
	echo "recording $name"
	tools/godot.sh --path . --resolution 1280x720 --write-movie "$rec/$name.avi" \
		--fixed-fps 30 --quit-after "$frames" "$@" --graphics=high > "$rec/$name.log" 2>&1
	if grep -q "SCRIPT ERROR" "$rec/$name.log"; then
		echo "script error, see $rec/$name.log" >&2
		exit 1
	fi
}

# A prospecting run on one site: name, site id
site() {
	record "$1" 1500 res://tools/SiteRun.tscn -- --autoplay --run-kind=prospect --site="$2" --run-seed=7
}

[ "$1" = "--cut" ] || tools/godot.sh --headless --path . --import > /dev/null 2>&1
if [ "$1" != "--cut" ] && [ "$1" != "--sites" ]; then
	record run 1500 Main.tscn -- --step=run --autoplay
	record dig 2400 Main.tscn -- --mission=dig --autoplay
	record chase 1500 res://missions/chase/Chase.tscn -- --autoplay
	record silence 2700 res://bosses/silence/SilenceDemo.tscn -- --autoplay
fi
if [ "$1" != "--cut" ]; then
	site plains plains_of_dust
	site polar polar_rim
	site ash ash_ridge
fi

# Short looping clips (animated WebP plays inline on GitHub): name, source, start, length
clip() {
	ffmpeg -v error -y -ss "$3" -t "$4" -i "$rec/$2.avi" -an \
		-vf "fps=12,scale=640:-2:flags=lanczos" -c:v libwebp_anim -quality 55 -loop 0 "$out/$1.webp"
}
if [ "$1" != "--sites" ]; then
	clip surface-run run 40 9
	clip mining dig 19 10
	clip chase chase 28 9
	clip final-boss silence 52 9
fi
clip site-plains-of-dust plains 12 6
clip site-polar-rim polar 12 6
clip site-ash-ridge ash 12 6

ls -lh "$out"
