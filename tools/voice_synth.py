"""Records audio/voice/manifest.json (from tools/voice_lines.gd) with Microsoft's
neural US voices through the edge-tts package (needs internet and
`pip install edge-tts`). Writes one MP3 per line, named by its text.

    python tools/voice_synth.py            # every line
    python tools/voice_synth.py 3f11ba95a803.mp3   # just these files
    python tools/voice_synth.py --audition         # one sample per candidate voice
                                                   # into out/voice-audition/

Then re-import (tools/godot.sh --headless --path . --import).
"""

import asyncio
import json
import pathlib
import sys

import edge_tts

ROOT = pathlib.Path(__file__).resolve().parent.parent
VOICE_DIR = ROOT / "audio" / "voice"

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


async def audition() -> None:
    AUDITION_DIR.mkdir(parents=True, exist_ok=True)
    for role, (text, candidates) in AUDITION.items():
        for c in candidates + [ROLES[role]]:  # plus today's voice, to compare
            name = "current" if c is ROLES[role] else c["voice"]
            out = AUDITION_DIR / f'{role}-{name}.mp3'
            for attempt in range(3):  # the service now and then sends nothing
                try:
                    await edge_tts.Communicate(text, c["voice"], rate=c["rate"], pitch=c["pitch"]).save(str(out))
                    print(f'{out}  rate {c["rate"]} pitch {c["pitch"]}')
                    break
                except edge_tts.exceptions.NoAudioReceived:
                    out.unlink(missing_ok=True)
                    await asyncio.sleep(2.0)
            else:
                print(f'NO AUDIO  {c["voice"]}')


async def record(line: dict) -> None:
    role = ROLES[line["role"]]
    out = VOICE_DIR / line["file"]
    tts = edge_tts.Communicate(line["speak"], role["voice"], rate=role["rate"], pitch=role["pitch"])
    await tts.save(str(out))
    print(f'{line["file"]}  {line["role"]:8} {role["voice"]:22} {line["text"]}')


async def main(only: set) -> None:
    lines = json.loads((VOICE_DIR / "manifest.json").read_text(encoding="utf-8"))
    count = 0
    for line in lines:
        if only and line["file"] not in only:
            continue
        await record(line)
        count += 1
    print(f"voice_synth: {count} clips in {VOICE_DIR}")


if __name__ == "__main__":
    if "--audition" in sys.argv:
        asyncio.run(audition())
    else:
        asyncio.run(main(set(sys.argv[1:])))
