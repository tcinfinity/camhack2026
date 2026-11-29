"""Records the lines in audio/voice/manifest.json with Microsoft's neural voices
through the edge-tts package (needs internet). Run tools/voice.sh, which updates
the manifest first and imports afterwards.

    voice_synth.py              # missing and stale lines only
    voice_synth.py --all        # every line
    voice_synth.py --prune      # also delete clips no line uses
    voice_synth.py --dry-run    # say what would happen, change nothing
    voice_synth.py radio:run_start card_end_spoken.mp3   # just these (id or file)
    voice_synth.py --audition   # one sample per candidate voice into out/voice-audition/

A line is stale when its words, or its role's voice setting, changed since it
was recorded.
"""

import argparse
import asyncio
import hashlib
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
VOICE_DIR = ROOT / "audio" / "voice"
MANIFEST = VOICE_DIR / "manifest.json"

# THE setting: change a role's voice here, then record the set again.
# role -> neural voice and delivery. Houston is a calm, warm CAPCOM; the
# narrator takes her time; the Solkin speak slowly and low (the game's Solkin
# bus pitches them down further and adds an echo).
ROLES = {
    "control": {"voice": "en-US-AndrewNeural", "rate": "+4%", "pitch": "-2Hz"},
    "narrator": {"voice": "en-US-AvaNeural", "rate": "-6%", "pitch": "-2Hz"},
    "solkin": {"voice": "en-US-SteffanNeural", "rate": "-18%", "pitch": "-8Hz"},
}


# --audition: role -> (one sample line, candidate settings like ROLES)
AUDITION = {
    "narrator": (
        "Good flying. The worst of the rocks are behind you. Get some rest; the landing won't be gentle.",
        [
            {"voice": "en-US-EmmaMultilingualNeural", "rate": "-6%", "pitch": "-2Hz"},
            {"voice": "en-US-AvaMultilingualNeural", "rate": "-6%", "pitch": "-1Hz"},
            {"voice": "en-GB-RyanNeural", "rate": "-5%", "pitch": "-2Hz"},
            {"voice": "en-GB-SoniaNeural", "rate": "-5%", "pitch": "-1Hz"},
        ],
    ),
    "control": (
        "Last Signal, Houston. Vehicle is fuelled and the count is running.",
        [
            {"voice": "en-US-BrianMultilingualNeural", "rate": "-2%", "pitch": "-2Hz"},
            {"voice": "en-US-EricNeural", "rate": "-2%", "pitch": "-2Hz"},
            {"voice": "en-AU-WilliamMultilingualNeural", "rate": "-2%", "pitch": "-2Hz"},
            {"voice": "en-US-ChristopherNeural", "rate": "-2%", "pitch": "+0Hz"},
        ],
    ),
}
AUDITION_DIR = ROOT / "out" / "voice-audition"


def edge():
    import edge_tts  # only when something is recorded

    return edge_tts


async def speak(text: str, setting: dict, out: pathlib.Path) -> bool:
    """Records one clip; leaves `out` as it was when the service fails."""
    edge_tts = edge()
    tmp = out.with_suffix(".part")
    for _ in range(3):  # the service now and then sends nothing
        try:
            tts = edge_tts.Communicate(text, setting["voice"], rate=setting["rate"], pitch=setting["pitch"])
            await tts.save(str(tmp))
            tmp.replace(out)
            return True
        except Exception as error:  # network or service trouble
            last = error
            tmp.unlink(missing_ok=True)
            await asyncio.sleep(2.0)
    print(f"FAILED {out.name}: {type(last).__name__}")
    return False


async def audition() -> None:
    AUDITION_DIR.mkdir(parents=True, exist_ok=True)
    for role, (text, candidates) in AUDITION.items():
        for c in candidates + [ROLES[role]]:  # plus today's voice, to compare
            name = "current" if c is ROLES[role] else c["voice"]
            out = AUDITION_DIR / f"{role}-{name}.mp3"
            if await speak(text, c, out):
                print(f'{out}  {c["voice"]} rate {c["rate"]} pitch {c["pitch"]}')


def text_hash(text: str) -> str:
    """The same as VoiceLines.text_hash."""
    return hashlib.sha256(text.strip().encode()).hexdigest()[:12]


def signature(role: str) -> str:
    setting = ROLES[role]
    return f'{setting["voice"]}|{setting["rate"]}|{setting["pitch"]}'


def status(line: dict) -> str:
    if not (VOICE_DIR / line["file"]).exists():
        return "missing"
    if line["hash"] != text_hash(line["speak"]):
        return "stale"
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
    count = {"missing": 0, "stale": 0, "ok": 0}
    recorded = failed = 0
    for line in lines:
        state = status(line)
        count[state] += 1
        if only:
            wanted = line["id"] in only or line["file"] in only
        else:
            wanted = args.all or state != "ok"
        if not wanted:
            continue
        print(f'{state:8} {line["role"]:8} {line["id"]:32} {line["text"]}')
        if args.dry_run:
            continue
        name = own_file(line, lines)
        if await speak(line["speak"], ROLES[line["role"]], VOICE_DIR / name):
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
        f'voice_synth: {len(lines)} lines ({count["ok"]} ok, {count["stale"]} stale, {count["missing"]} missing); '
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
    options = parser.parse_args()
    if options.audition:
        asyncio.run(audition())
    else:
        raise SystemExit(asyncio.run(main(options)))
