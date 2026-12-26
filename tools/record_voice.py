"""The page behind tools/record.sh: shows each line of the game, records it from
the microphone and saves it as the line's clip.

A take is trimmed, levelled like every other clip and written to audio/voice/,
with "voiced_by": "human:<name>" in the manifest, so tools/voice.sh leaves it
alone. The untouched recording is kept in out/voice-takes/. Only this computer
can reach the page (127.0.0.1).
"""

import argparse
import http.server
import json
import pathlib
import re
import subprocess
import sys
import threading
import urllib.parse
import webbrowser

sys.dont_write_bytecode = True
import voice_synth
from voice_backends import write_mp3

RATE = 48000
TAKES = voice_synth.ROOT / "out" / "voice-takes"
PAGE = pathlib.Path(__file__).with_name("record.html")
MAX_TAKE = 50 * 1024 * 1024
LOCK = threading.Lock()


def trim(samples, rate: int):
    """Cuts the silence off both ends, leaving a breath."""
    import numpy as np

    frame = rate // 50
    count = samples.size // frame
    if count < 5:
        raise ValueError("that take is too short")
    level = np.sqrt((samples[: count * frame].reshape(-1, frame) ** 2).mean(axis=1))
    loud = float(np.percentile(level, 95))
    if loud < 0.002:
        raise ValueError("nothing was heard: check the microphone")
    # above the room's own noise, and within 30 dB of the voice
    voiced = np.flatnonzero(level > max(loud * 0.03, float(np.percentile(level, 10)) * 2.0))
    if voiced.size == 0:
        raise ValueError("no voice stood out from the noise")
    start = max(0, voiced[0] * frame - rate // 10)
    return samples[start : (voiced[-1] + 1) * frame + rate // 5]


def save_take(line_id: str, name: str, audio: bytes) -> dict:
    import numpy as np

    TAKES.mkdir(parents=True, exist_ok=True)
    raw = TAKES / (re.sub(r"[^\w-]", "_", line_id) + ".webm")
    raw.write_bytes(audio)
    # 80 Hz high-pass: desk thumps and mains hum
    command = ["ffmpeg", "-v", "error", "-i", str(raw), "-af", "highpass=f=80"]
    command += ["-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"]
    done = subprocess.run(command, capture_output=True)
    if done.returncode != 0:
        raise ValueError("the recording could not be read")
    samples = trim(np.frombuffer(done.stdout, dtype=np.float32).copy(), RATE)
    with LOCK:
        lines = json.loads(voice_synth.MANIFEST.read_text(encoding="utf-8"))
        line = next(entry for entry in lines if entry["id"] == line_id)
        file = voice_synth.own_file(line, lines)
        tmp = voice_synth.VOICE_DIR / (file + ".part")
        write_mp3(samples, RATE, tmp)
        tmp.replace(voice_synth.VOICE_DIR / file)
        who = re.sub(r"[^\w .'-]", "", name).strip() or "unnamed"
        line.update(file=file, hash=voice_synth.text_hash(line["speak"]), voiced_by=voice_synth.HUMAN + who)
        voice_synth.save(lines)
    return {"file": file, "voiced_by": line["voiced_by"], "seconds": round(samples.size / RATE, 1)}


def listing() -> list:
    lines = json.loads(voice_synth.MANIFEST.read_text(encoding="utf-8"))
    return [
        {
            "id": line["id"],
            "role": line["role"],
            "speak": line["speak"],
            "file": line["file"],
            "person": line.get("voiced_by", "")[len(voice_synth.HUMAN) :] if voice_synth.by_person(line) else "",
            "retake": voice_synth.status(line) == "retake",
        }
        for line in lines
    ]


class Handler(http.server.BaseHTTPRequestHandler):
    def local(self) -> bool:
        """Only our own page: another site cannot name this host or origin."""
        ours = {f"127.0.0.1:{self.server.server_port}", f"localhost:{self.server.server_port}"}
        origin = self.headers.get("Origin")
        return self.headers.get("Host") in ours and (origin is None or origin.removeprefix("http://") in ours)

    def answer(self, code: int, body: bytes, kind: str) -> None:
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def json(self, code: int, value) -> None:
        self.answer(code, json.dumps(value).encode(), "application/json")

    def do_GET(self) -> None:
        if not self.local():
            return self.json(403, {"error": "only from this computer"})
        path = urllib.parse.urlparse(self.path).path
        if path == "/":
            return self.answer(200, PAGE.read_bytes(), "text/html; charset=utf-8")
        if path == "/lines":
            return self.json(200, listing())
        if path.startswith("/clip/"):
            name = urllib.parse.unquote(path[6:])
            if name in {line["file"] for line in listing()} and (voice_synth.VOICE_DIR / name).exists():
                return self.answer(200, (voice_synth.VOICE_DIR / name).read_bytes(), "audio/mpeg")
        self.json(404, {"error": "not found"})

    def do_POST(self) -> None:
        if not self.local():
            return self.json(403, {"error": "only from this computer"})
        url = urllib.parse.urlparse(self.path)
        if url.path == "/finish":
            self.json(200, {})
            threading.Thread(target=self.server.shutdown).start()
            return
        size = int(self.headers.get("Content-Length") or 0)
        if url.path != "/take" or not 0 < size <= MAX_TAKE:
            return self.json(400, {"error": "no recording in that"})
        query = urllib.parse.parse_qs(url.query)
        line_id = query.get("id", [""])[0]
        audio = self.rfile.read(size)
        if line_id not in {line["id"] for line in listing()}:
            return self.json(404, {"error": "no such line"})
        try:
            self.json(200, save_take(line_id, query.get("name", [""])[0], audio))
        except ValueError as error:
            self.json(422, {"error": str(error)})

    def log_message(self, *_args) -> None:
        pass


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--no-open", action="store_true", help="do not open the browser")
    options = parser.parse_args()
    server = http.server.ThreadingHTTPServer(("127.0.0.1", options.port), Handler)
    address = f"http://127.0.0.1:{options.port}/"
    print(f"Recording page: {address}  (Finish on the page, or Ctrl-C here)", flush=True)
    if not options.no_open:
        webbrowser.open(address)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
