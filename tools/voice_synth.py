"""Records the lines in audio/voice/manifest.json, one engine at a time: each
role's engine is in tools/voice_refs/voices.json (voice_backends.py has them all).
Run tools/voice.sh, which updates the manifest first, sets up each engine's uv
environment and imports afterwards.

    voice_synth.py              # missing and stale lines only
    voice_synth.py --all        # every line
    voice_synth.py --prune      # also delete clips no line uses
    voice_synth.py --dry-run    # say what would happen, change nothing
    voice_synth.py radio:run_start card_end_spoken.mp3   # just these (id or file)
    voice_synth.py --audition   # samples per candidate voice into out/voice-audition2/

A line is stale when its words, or its role's voice setting (which names the
backend), changed since it was recorded. A line a person recorded (tools/record.sh) is never
replaced by an engine; if its words change it is listed as "retake" until someone
records it again.
"""

import argparse
import asyncio
import hashlib
import json
import os
import pathlib
import shlex
import sys

sys.dont_write_bytecode = True  # no __pycache__ in tools/
import voice_backends

ROOT = pathlib.Path(__file__).resolve().parent.parent
VOICE_DIR = ROOT / "audio" / "voice"
MANIFEST = VOICE_DIR / "manifest.json"
CAST = voice_backends.cast()
# The engine this process runs: the environment only has one engine's packages.
NAME = os.environ.get("VOICE_ENGINE") or CAST["control"]["engine"]
BACKEND = voice_backends.BACKENDS[NAME]
HUMAN = "human:"  # voiced_by of a line a person recorded

# --audition: role -> {short name: line}; every candidate voice says each one
AUDITION = {
    "control": {
        "calm": "Last Signal, Houston. Vehicle is fuelled and the count is running.",
        "chase": "Get out of that lane before it lands.",
        "count": "Five.",
    },
    "narrator": {
        "tagline": "You see the past. You control the future.",
        "card": "Good flying. The worst of the rocks are behind you. Get some rest; the landing won't be gentle.",
    },
}
AUDITION_DIR = ROOT / "out" / "voice-audition2"


async def speak(text: str, setting: dict, out: pathlib.Path) -> bool:
    """Records one clip; leaves `out` as it was when the engine fails."""
    tmp = out.with_suffix(".part")
    for attempt in range(3):  # the online services now and then send nothing
        try:
            await BACKEND.record(text, setting, tmp)
            tmp.replace(out)
            return True
        except Exception as error:  # network, service or engine trouble
            last = error
            tmp.unlink(missing_ok=True)
            if attempt < 2:
                await asyncio.sleep(2.0)
    print(f"FAILED {out.name}: {type(last).__name__}: {last}")
    return False


async def audition() -> int:
    """<role>-<line>-<engine>-<voice>.mp3, plus the engine's current setting."""
    AUDITION_DIR.mkdir(parents=True, exist_ok=True)
    failed = 0
    for role, texts in AUDITION.items():
        candidates = dict(BACKEND.candidates[role])
        if NAME == "edge":
            candidates["current"] = BACKEND.roles[role]  # today's voice, to compare
        for voice, setting in candidates.items():
            for line, text in texts.items():
                out = AUDITION_DIR / f"{role}-{line}-{NAME}-{voice}.mp3"
                if await speak(text, setting, out):
                    print(out)
                else:
                    failed += 1
    return 1 if failed else 0


def text_hash(text: str) -> str:
    """The same as VoiceLines.text_hash."""
    return hashlib.sha256(text.strip().encode()).hexdigest()[:12]


def signature(role: str) -> str:
    who = CAST[role]
    return voice_backends.BACKENDS[who["engine"]].signature(who["setting"])


def by_person(line: dict) -> bool:
    return str(line.get("voiced_by", "")).startswith(HUMAN)


def status(line: dict) -> str:
    if not (VOICE_DIR / line["file"]).exists():
        return "missing"
    if line["hash"] != text_hash(line["speak"]):
        return "retake" if by_person(line) else "stale"
    if by_person(line):
        return "ok"
    if line.get("voiced_by", signature(line["role"])) != signature(line["role"]):
        return "stale"
    return "ok"


def own_file(line: dict, lines: list) -> str:
    """A file this line may overwrite: not one other lines say other words with."""
    shared = any(o is not line and o["file"] == line["file"] and o["speak"] != line["speak"] for o in lines)
    return line["id"].replace(":", "_") + ".mp3" if shared else line["file"]


def save(lines: list) -> None:
    # as Godot's JSON.stringify writes it, so a run leaves no noise in the diff
    text = json.dumps(lines, indent="\t", ensure_ascii=False, sort_keys=True)
    MANIFEST.write_text(text + "\n", encoding="utf-8")


def unused(lines: list) -> list:
    used = {line["file"] for line in lines}
    return sorted(f for f in VOICE_DIR.glob("*.mp3") if f.name not in used)


async def main(args: argparse.Namespace) -> int:
    lines = json.loads(MANIFEST.read_text(encoding="utf-8"))
    only = set(args.only)
    count = {"missing": 0, "stale": 0, "retake": 0, "ok": 0}
    recorded = failed = 0
    for line in lines:
        if CAST[line["role"]]["engine"] != NAME:
            continue
        state = status(line)
        count[state] += 1
        if state == "retake":
            print(f'retake   {line["voiced_by"]:14} {line["id"]:32} {line["text"]}')
        if only:
            wanted = line["id"] in only or line["file"] in only
        else:
            wanted = (args.all or state != "ok") and not by_person(line)
        if not wanted:
            continue
        print(f'{state:8} {line["role"]:8} {line["id"]:32} {line["text"]}')
        if args.dry_run:
            continue
        name = own_file(line, lines)
        if await speak(line["speak"], CAST[line["role"]]["setting"], VOICE_DIR / name):
            line.update(file=name, hash=text_hash(line["speak"]), voiced_by=signature(line["role"]))
            save(lines)  # a run stopped half-way keeps what it has
            recorded += 1
        else:
            failed += 1
    leftover = unused(lines)
    for clip in leftover:
        print(f"unused   {clip.name}")
        if args.prune and not args.dry_run:
            clip.unlink()
            clip.with_name(clip.name + ".import").unlink(missing_ok=True)
    pruned = len(leftover) if args.prune and not args.dry_run else 0
    print(
        f'voice_synth: {NAME}: {sum(count.values())} lines ({count["ok"]} ok, {count["stale"]} stale, {count["missing"]} missing, {count["retake"]} to retake); '
        f"recorded {recorded}, failed {failed}, unused {len(leftover)}, pruned {pruned}"
    )
    return 1 if failed else 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("only", nargs="*", help="line ids or file names")
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--prune", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--audition", action="store_true")
    parser.add_argument("--uv-args", action="store_true", help="print the engine's uv flags (for voice.sh)")
    parser.add_argument("--engines", action="store_true", help="print the engines the roles use (for voice.sh)")
    options = parser.parse_args()
    if options.engines:
        print(*sorted({who["engine"] for who in CAST.values()}))
        raise SystemExit(0)
    if options.uv_args:
        print(shlex.join(BACKEND.uv))
        raise SystemExit(0)
    # only elevenlabs needs anything (a key); a dry run records nothing
    problem = getattr(BACKEND, "ready", str)()
    if problem and not options.dry_run:
        raise SystemExit(problem)
    raise SystemExit(asyncio.run(audition() if options.audition else main(options)))
