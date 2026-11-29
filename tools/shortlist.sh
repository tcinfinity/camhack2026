#!/bin/sh
# Records and cuts the 4 minute shortlist video (docs/media/shortlist.md) to
# out/shortlist/ (git-ignored). Needs ffmpeg with libx264 and drawtext.
# Usage: tools/shortlist.sh              (records everything, then cuts; windows open)
#        tools/shortlist.sh --record a b (re-records only those pieces)
#        tools/shortlist.sh --cut        (re-cuts the last recordings)
set -e
cd "$(dirname "$0")/.."
work=out/shortlist
rec=$work/rec
mkdir -p "$rec"

record() { # name, most frames at 30 fps, godot args...
	name=$1 frames=$2
	shift 2
	case " $only " in *" $name "* | "  ") ;; *) return 0 ;; esac
	echo "recording $name"
	tools/godot.sh --path . --write-movie "$rec/$name.avi" --fixed-fps 30 --quit-after "$frames" \
		"$@" --graphics=high > "$rec/$name.log" 2>&1
	if grep -q "SCRIPT ERROR" "$rec/$name.log"; then
		echo "script error, see $rec/$name.log" >&2
		exit 1
	fi
}

stage=res://tools/ShortlistStage.tscn
siterun=res://tools/SiteRun.tscn
only=""
if [ "$1" != "--cut" ]; then
	if [ "$1" = "--record" ]; then shift; only="$*"; fi
	tools/godot.sh --headless --path . --import > /dev/null 2>&1
	record present 18000 $stage -- --present --windowed --autoplay --soak --shot=present
	record hub 1300 $stage -- --present --windowed --shot=hub --section=hub
	record loadout 300 $stage -- --present --windowed --shot=loadout
	record dig 900 $stage -- --present --windowed --shot=dig
	record landing 1500 $stage -- --windowed --autoplay --shot=landing --mission=landing
	record ridge 330 $stage -- --present --windowed --shot=ridge
	record fire 900 $siterun -- --autoplay --fire --run-kind=prospect --site=deep_canyon --run-seed=3
	record miniboss 2100 $siterun -- --autoplay --run-kind=prospect --site=deep_canyon --run-echo --run-seed=7
	record plains 900 $siterun -- --autoplay --run-kind=prospect --site=plains_of_dust --run-seed=7
	record polar 1350 $siterun -- --autoplay --run-kind=prospect --site=polar_rim --run-seed=7
	record ash 1200 $siterun -- --autoplay --run-kind=prospect --site=ash_ridge --run-seed=7
fi
[ -z "$only" ] || exit 0

font=hud/fonts/ChakraPetch-SemiBold.ttf
video="-r 30 -c:v libx264 -preset veryfast -crf 16 -pix_fmt yuv420p"
audio="-c:a pcm_s16le -ar 48000 -ac 2"
n=0
total=0
: > "$work/list.txt"
: > "$work/cuts.tsv"

# Letter-spaced capitals, as the trailer sets them.
spaced() { printf '%s' "$1" | python3 -c 'import sys; print(" ".join(sys.stdin.read()), end="")'; }

seg() { # source, start, length, [caption]
	n=$((n + 1))
	src=$rec/$1.avi
	[ "$1" = trailer ] && src=docs/media/trailer.mp4
	vf="scale=1920:1080:flags=lanczos,fps=30"
	if [ -n "$4" ]; then
		end=$(awk -v l="$3" 'BEGIN {print (l < 3.8 ? l : 3.8)}')
		spaced "$4" > "$work/cap$n.txt"
		vf="$vf,drawtext=fontfile=$font:textfile=$work/cap$n.txt:fontcolor=white:fontsize=52:x=(w-tw)/2:y=h*0.72:shadowcolor=black@0.85:shadowx=0:shadowy=3:borderw=2:bordercolor=black@0.45:alpha='min(1,t/0.4)*min(1,max(0,($end-t)/0.4))'"
	fi
	out=$(awk -v l="$3" 'BEGIN {print l - 0.08}')
	af="aresample=48000,afade=t=in:d=0.08,afade=t=out:st=$out:d=0.08"
	[ "$1" = trailer ] && af="$af,volume=0"   # the bed carries the end card
	ffmpeg -v error -y -ss "$2" -t "$3" -i "$src" -vf "$vf" -af "$af" $video $audio "$work/seg$n.mov"
	echo "file 'seg$n.mov'" >> "$work/list.txt"
	printf '%s\t%s\t%s\t%s\t%s\n' "$total" "$1" "$2" "$3" "$4" >> "$work/cuts.tsv"
	total=$(awk -v t="$total" -v l="$3" 'BEGIN {print t + l}')
}

# 1. Cold open: the trailer's launch and its captions
seg present 9.0 5 "EVERY JOURNEY STARTS"
seg present 14.0 4
seg present 18.0 3
seg present 22.0 3 "WITH A SINGLE SIGNAL"
seg present 24.0 2
seg present 26.6 3
# 2. Asteroid field: the delay
seg present 27.5 4 "EVERY ORDER ARRIVES LATE"
seg present 31.5 4
seg present 37.5 5
seg present 46.0 6
seg present 55.0 3
seg present 61.5 3
# 3. Landing and base arrival
seg landing 2.0 3 "LAND THROUGH THE STORM"
seg landing 14.0 5
seg landing 31.0 3
seg landing 40.0 4
# 4. Surface run, Deep Canyon
seg present 70.0 4 "STEER FOR WHERE YOU WILL BE"
seg present 133.0 5
seg fire 8.0 6
seg present 101.0 6
seg present 146.0 4
seg present 224.0 5
# 5. Globe and the other sites
seg hub 26.0 3 "CHOOSE YOUR GROUND"
seg hub 30.0 2
seg plains 23.0 5
seg polar 37.0 5
seg ash 32.0 5
# 6. Mining
seg present 164.0 4 "DIG BLIND, BY SONAR"
seg present 172.0 4
seg present 177.5 4
seg dig 1.0 5
seg dig 11.0 4
seg hub 36.0 4
# 7. Base, optics, upgrade tree, rover
seg hub 2.5 5 "SEE FURTHER. BUILD BIGGER."
seg hub 8.5 4
seg hub 14.0 4
seg hub 19.0 4
seg loadout 0.8 7
seg present 231.0 4
# 8. Story and the Echo
seg present 188.0 4 "SOMETHING IS FOLLOWING"
seg present 199.0 8
seg present 207.0 3
seg present 219.0 3
seg ridge 4.0 7
seg miniboss 30.0 6
# 9. The Silence
seg present 246.5 4 "DON'T REACT. PREDICT."
seg present 262.0 4
seg present 267.0 6
seg present 294.0 5
seg present 300.0 4
seg present 308.0 4
seg present 317.0 3
seg present 325.0 5
# 10. To be continued, and the title
seg present 332.2 2.5
seg trailer 11.0 4

echo "cut: $total s"
awk -v t="$total" 'BEGIN {exit !(t <= 240)}' || { echo "over 4:00" >&2; exit 1; }

# The soundtrack, one bed across every cut; its changes fall on sections 8, 9 and 10.
bed="$work/bed.wav"
part() { # file, seconds, fade
	src=audio/music/$1.mp3
	if [ "$1" = beyond_the_red ]; then   # it ends in 4 s of silence: loop without
		src=$work/beyond.wav
		ffmpeg -v error -y -i audio/music/beyond_the_red.mp3 -t 101.4 "$src"
	fi
	ffmpeg -v error -y -stream_loop -1 -i "$src" -t "$2" \
		-af "aresample=48000,loudnorm=I=-20:TP=-3,afade=t=in:d=$3,afade=t=out:st=$(awk -v l="$2" -v f="$3" 'BEGIN {print l - f}'):d=$3" \
		-ar 48000 -ac 2 "$4"
}
at8=$(awk -F'\t' '$5 == "SOMETHING IS FOLLOWING" {print $1}' "$work/cuts.tsv")
at9=$(awk -F'\t' '$5 == "DON'"'"'T REACT. PREDICT." {print $1}' "$work/cuts.tsv")
end9=$(awk -v t="$total" 'BEGIN {print t - 6.5}')
len() { awk -v a="$1" -v b="$2" 'BEGIN {print b - a}'; }
part beyond_the_red "$at8" 1.0 "$work/bed1.wav"
part dunes_of_tharsis "$(len "$at8" "$at9")" 0.6 "$work/bed2.wav"
part boss_battle "$(len "$at9" "$end9")" 0.4 "$work/bed3.wav"
part beyond_the_red 6.5 1.5 "$work/bed4.wav"
ffmpeg -v error -y -i "$work/bed1.wav" -i "$work/bed2.wav" -i "$work/bed3.wav" -i "$work/bed4.wav" \
	-filter_complex "concat=n=4:v=0:a=1" "$bed"

final=$work/last-signal-shortlist.mp4
mix="[0:a]volume=1.0[g];[1:a]volume=0.65[m];[g][m]amix=inputs=2:normalize=0,loudnorm=I=-16:TP=-1.5:LRA=11,aresample=48000[a]"
ffmpeg -v error -y -f concat -safe 0 -i "$work/list.txt" -i "$bed" -filter_complex "$mix" -map 0:v -map "[a]" \
	-c:v libx264 -preset medium -crf 19 -pix_fmt yuv420p -c:a aac -b:a 192k -t "$total" -movflags +faststart "$final"
# The upload copy: two passes to stay under 100 MB.
small=$work/last-signal-shortlist-upload.mp4
for pass in 1 2; do
	ffmpeg -v error -y -i "$final" -c:v libx264 -preset slow -b:v 2900k -pass $pass -passlogfile "$work/pass" \
		-pix_fmt yuv420p -c:a aac -b:a 128k -movflags +faststart $([ $pass = 1 ] && echo "-f mp4 /dev/null" || echo "$small")
done

ffmpeg -v error -y -i "$final" -vf "fps=1/5,scale=320:-2,drawtext=fontfile=$font:text='%{pts\:hms}':fontcolor=yellow:fontsize=18:x=4:y=4,tile=6x8" \
	-frames:v 1 "$work/contact.png"
ls -l "$final" "$small" "$work/contact.png"
