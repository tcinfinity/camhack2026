#!/bin/sh
# Records the game and rebuilds the README's trailer and clips in docs/media/.
# Usage: tools/media.sh          (records, then cuts; about 10 minutes, windows open)
#        tools/media.sh --cut    (re-cut the last recordings only)
# Needs ffmpeg with libx264, libwebp and drawtext. The cut times below are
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

if [ "$1" != "--cut" ]; then
	tools/godot.sh --headless --path . --import > /dev/null 2>&1
	record launch 2100 Main.tscn -- --step=launch --autoplay
	record landing 1500 Main.tscn -- --mission=landing --autoplay
	record base 300 res://base/Base.tscn -- --base-state=all3 --camera-tier=4
	record run 1500 Main.tscn -- --step=run --autoplay
	record dig 2400 Main.tscn -- --mission=dig --autoplay
	record chase 1500 res://missions/chase/Chase.tscn -- --autoplay
	record silence 2700 res://bosses/silence/SilenceDemo.tscn -- --autoplay
fi

# Short looping clips (animated WebP plays inline on GitHub): name, source, start, length
clip() {
	ffmpeg -v error -y -ss "$3" -t "$4" -i "$rec/$2.avi" -an \
		-vf "fps=12,scale=640:-2:flags=lanczos" -c:v libwebp_anim -quality 55 -loop 0 "$out/$1.webp"
}
clip surface-run run 40 9
clip mining dig 19 10
clip chase chase 28 9
clip final-boss silence 52 9

# The trailer: cuts with a caption, over the game's own music
n=0
: > "$rec/list.txt"
video="-r 30 -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -an"
card() { # text, small line, length
	n=$((n + 1))
	ffmpeg -v error -y -f lavfi -i "color=c=black:s=1280x720:r=30:d=$3" -vf \
		"drawtext=text='$1':fontcolor=white:fontsize=60:x=(w-tw)/2:y=(h-th)/2-24,drawtext=text='$2':fontcolor=0x5fd8ff:fontsize=28:x=(w-tw)/2:y=h/2+40" \
		$video "$rec/seg$n.mp4"
	echo "file 'seg$n.mp4'" >> "$rec/list.txt"
}
seg() { # source, start, length, caption, caption height where the HUD needs it
	n=$((n + 1))
	ffmpeg -v error -y -ss "$2" -t "$3" -i "$rec/$1.avi" -vf \
		"scale=1280:720,drawtext=text='$4':fontcolor=white:fontsize=34:box=1:boxcolor=black@0.6:boxborderw=14:x=(w-tw)/2:y=${5:-96}" \
		$video "$rec/seg$n.mp4"
	echo "file 'seg$n.mp4'" >> "$rec/list.txt"
}
card "LAST SIGNAL" "Every order arrives late" 3
seg launch 16 6 "Launch from Earth"
seg landing 0 4 "Cross to Mars"
seg landing 22 4 "Land in a dust storm"
seg landing 40 4 "Set up a base"
seg base 0 3 "And grow it"
seg run 16 8 "Steer for where you will be"
seg dig 22 6 "Dig by sonar, five seconds behind" 545
card "Something out there" "has noticed you are always behind" 3
seg chase 4 5 "You are not alone" 270
seg chase 30 6 "Lead it into the strike" 270
seg silence 1 4 "The Silence"
seg silence 20 4 ''
seg silence 55 6 ''
card "LAST SIGNAL" "CamHack 2026 · Out of Sync" 4

length=$(for f in $(sed "s/file '\(.*\)'/\1/" "$rec/list.txt"); do
	ffprobe -v error -show_entries format=duration -of csv=p=0 "$rec/$f"; done | awk '{s += $1} END {print s}')
fade=$(awk -v l="$length" 'BEGIN {print l - 3}')
ffmpeg -v error -y -f concat -safe 0 -i "$rec/list.txt" -i audio/music/beyond_the_red.mp3 \
	-map 0:v -map 1:a -c:v libx264 -preset slow -crf 27 -maxrate 950k -bufsize 1900k -pix_fmt yuv420p -c:a aac -b:a 96k -af "afade=t=out:st=$fade:d=3" \
	-t "$length" -movflags +faststart "$out/trailer.mp4"
ffmpeg -v error -y -ss 27 -t 6 -i "$out/trailer.mp4" -an \
	-vf "fps=10,scale=854:-2:flags=lanczos" -c:v libwebp_anim -quality 50 -loop 0 "$out/trailer-preview.webp"
ls -lh "$out"
