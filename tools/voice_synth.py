"""Records audio/voice/manifest.json (from tools/voice_lines.gd) with Microsoft's
neural US voices through the edge-tts package (needs internet and
`pip install edge-tts`). Writes one MP3 per line, named by its text.

    python tools/voice_synth.py            # every line
    python tools/voice_synth.py 3f11ba95a803.mp3   # just these files

Then re-import (tools/godot.sh --headless --path . --import).
"""

import asyncio
import json
import pathlib
import sys

import edge_tts

ROOT = pathlib.Path(__file__).resolve().parent.parent
VOICE_DIR = ROOT / "audio" / "voice"

# role -> neural voice and delivery. Houston is a calm, warm CAPCOM; the
# narrator takes her time; the Solkin speak slowly and low (the game's Solkin
# bus pitches them down further and adds an echo).
ROLES = {
    "control": {"voice": "en-US-AndrewNeural", "rate": "+4%", "pitch": "-2Hz"},
    "narrator": {"voice": "en-US-AvaNeural", "rate": "-6%", "pitch": "-2Hz"},
    "solkin": {"voice": "en-US-SteffanNeural", "rate": "-18%", "pitch": "-8Hz"},
}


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
    asyncio.run(main(set(sys.argv[1:])))
