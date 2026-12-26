"""The speech engines voice_synth.py can record with. Each backend has its own
role settings, audition candidates and uv dependencies. tools/voice_refs/voices.json
says which engine speaks for each role; VOICE_BACKEND overrides it for all of them.

  edge        Microsoft neural voices via edge-tts. Online, no key. Unofficial
              client of a Microsoft service: no licence granted for the output.
  kokoro      Kokoro-82M via kokoro-onnx. Local. Model Apache-2.0, code MIT.
  qwen        Qwen3-TTS 1.7B through mlx-audio. Local, Apple silicon only.
              Apache-2.0. Speaks in the voice of a clip in tools/voice_refs/;
              ours were designed from a description, so they are nobody's voice.
  chatterbox  Resemble AI Chatterbox. Local. MIT; output carries an inaudible
              Perth watermark; the project is retired (August 2026).
  elevenlabs  Online, needs ELEVENLABS_API_KEY. The free plan is
              non-commercial only; commercial use needs a paid plan.

The local engines keep their model files in ~/.cache/last-signal-voices.
"""

import asyncio
import hashlib
import json
import os
import pathlib
import subprocess
import sys
import urllib.request

CACHE = pathlib.Path.home() / ".cache" / "last-signal-voices"
PEAK = 0.8
SPEECH_RMS = 0.085  # every clip talks this loud, so no line is quieter than the last


def write_mp3(samples, rate: int, out: pathlib.Path) -> None:
    """Mono float samples to an mp3, at the same speech level for every clip."""
    import numpy as np

    samples = np.asarray(samples, dtype=np.float32).reshape(-1)
    top = float(np.abs(samples).max()) if samples.size else 0.0
    if top == 0.0:
        raise RuntimeError("the engine returned silence")
    # The level while talking: the loudest 60 % of 50 ms frames, pauses left out.
    frame = rate // 20
    frames = samples[: samples.size // frame * frame].reshape(-1, frame) if samples.size >= frame else samples[None]
    power = np.sort((frames**2).mean(axis=1))[::-1]
    rms = float(np.sqrt(power[: max(1, int(power.size * 0.6))].mean()))
    samples = samples * (SPEECH_RMS / rms)
    # Peaks above PEAK bend over instead of clipping.
    knee = PEAK * 0.7
    over = np.abs(samples) > knee
    samples[over] = np.sign(samples[over]) * (knee + (PEAK - knee) * np.tanh((np.abs(samples[over]) - knee) / (PEAK - knee)))
    command = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(rate), "-ac", "1", "-i", "-"]
    command += ["-ar", "24000", "-b:a", "48k", "-f", "mp3", str(out)]
    subprocess.run(command, input=samples.tobytes(), check=True)


def download(url: str, out: pathlib.Path) -> pathlib.Path:
    if not out.exists():
        out.parent.mkdir(parents=True, exist_ok=True)
        print(f"downloading {out.name}")
        tmp = out.with_suffix(".part")
        urllib.request.urlretrieve(url, tmp)
        tmp.replace(out)
    return out


class Edge:
    uv = ["--with", "edge-tts"]
    # Houston is a calm, warm CAPCOM; the narrator takes her time; the Solkin
    # speak slowly and low (the game's Solkin bus pitches them down further).
    roles = {
        "control": {"voice": "en-US-AndrewNeural", "rate": "+4%", "pitch": "-2Hz"},
        "narrator": {"voice": "en-US-AvaNeural", "rate": "-6%", "pitch": "-2Hz"},
        "solkin": {"voice": "en-US-SteffanNeural", "rate": "-18%", "pitch": "-8Hz"},
    }
    candidates = {
        "control": {
            name: {"voice": voice, "rate": "-2%", "pitch": "-2Hz"}
            for name, voice in [
                ("brian", "en-US-BrianMultilingualNeural"),
                ("eric", "en-US-EricNeural"),
                ("william", "en-AU-WilliamMultilingualNeural"),
            ]
        },
        "narrator": {
            name: {"voice": voice, "rate": "-6%", "pitch": "-2Hz"}
            for name, voice in [
                ("emma", "en-US-EmmaMultilingualNeural"),
                ("ryan", "en-GB-RyanNeural"),
                ("sonia", "en-GB-SoniaNeural"),
            ]
        },
    }

    def signature(self, setting: dict) -> str:
        # no backend prefix: what the recorded manifest already says
        return f'{setting["voice"]}|{setting["rate"]}|{setting["pitch"]}'

    async def record(self, text: str, setting: dict, out: pathlib.Path) -> None:
        import edge_tts

        tts = edge_tts.Communicate(text, setting["voice"], rate=setting["rate"], pitch=setting["pitch"])
        await tts.save(str(out))


class Kokoro:
    uv = ["--python", "3.12", "--with", "kokoro-onnx"]
    MODELS = "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/"
    # THE voice settings, one per role (speed 1.0 is the model's own pace).
    # Change one here, then run tools/voice.sh: it re-records that role.
    roles = {
        "control": {"voice": "am_michael", "speed": 0.95},  # Houston
        "narrator": {"voice": "bf_emma", "speed": 0.92},
        "solkin": {"voice": "am_onyx", "speed": 0.8},
    }
    candidates = {
        "control": {
            name: {"voice": name, "speed": 1.0} for name in ["am_michael", "am_fenrir", "am_puck", "bm_george"]
        },
        "narrator": {
            name: {"voice": name, "speed": 0.92} for name in ["af_heart", "af_bella", "bf_emma", "bm_fable"]
        },
    }
    _model = None

    def signature(self, setting: dict) -> str:
        return f'kokoro:{setting["voice"]}|{setting["speed"]}'

    def model(self):
        if self._model is None:
            from kokoro_onnx import Kokoro as Engine

            files = [download(self.MODELS + f, CACHE / "kokoro" / f) for f in ("kokoro-v1.0.onnx", "voices-v1.0.bin")]
            self._model = Engine(*map(str, files))
        return self._model

    async def record(self, text: str, setting: dict, out: pathlib.Path) -> None:
        voice = setting["voice"]
        lang = "en-gb" if voice.startswith("b") else "en-us"
        write_mp3(*self.model().create(text, voice=voice, speed=setting["speed"], lang=lang), out)


class Qwen:
    """Says every line in the voice of one reference clip, so Houston stays the
    same person. The clips were made by the VoiceDesign model from the words in
    tools/voice_refs/README.md; add a .wav there to add a voice."""

    uv = ["--python", "3.12", "--with", "mlx-audio", "--with", "soundfile", "--with", "brotli>=1.2"]
    MODEL = "mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit"
    REFS = pathlib.Path(__file__).resolve().parent / "voice_refs"
    # What the clips say; the model needs the words as well as the sound.
    REFERENCE_TEXT = (
        "Morning. We've got your telemetry on the board and it all looks good from here. "
        "Take your time with it, watch your fuel, and call us when you're ready to go."
    )
    roles = {
        "control": {"voice": "houston-engineer"},
        "narrator": {"voice": "houston-woman"},
        "solkin": {"voice": "houston-veteran"},
    }
    candidates = {
        "control": {name: {"voice": name} for name in ["houston-engineer", "houston-veteran", "houston-woman"]},
        "narrator": {name: {"voice": name} for name in ["houston-woman"]},
    }
    _model = None

    def ready(self) -> str:
        if sys.platform != "darwin" or os.uname().machine != "arm64":
            return "qwen needs a Mac with Apple silicon"
        return ""

    def signature(self, setting: dict) -> str:
        return f'qwen:{setting["voice"]}'

    def model(self):
        if self._model is None:
            os.environ.setdefault("HF_HOME", str(CACHE / "hf"))
            from mlx_audio.tts.utils import load_model

            self._model = load_model(self.MODEL)
        return self._model

    async def record(self, text: str, setting: dict, out: pathlib.Path) -> None:
        import mlx.core as mx
        import numpy as np

        model = self.model()
        # the same take each time the same line is recorded
        mx.random.seed(int(hashlib.sha256(text.encode()).hexdigest()[:8], 16))
        parts = model.generate(
            text=text,
            ref_audio=str(self.REFS / f'{setting["voice"]}.wav'),
            ref_text=self.REFERENCE_TEXT,
            lang_code="English",
        )
        samples = np.concatenate([np.array(part.audio) for part in parts])
        # A runaway take: nobody needs a second a word and three more.
        if samples.size / model.sample_rate > 3.0 + len(text.split()):
            raise RuntimeError("the take is far too long")
        write_mp3(samples, model.sample_rate, out)


class Chatterbox:
    """One built-in voice. For others it copies a reference clip, which we make
    with a Kokoro voice, so no real person's voice is cloned."""

    uv = ["--python", "3.11", "--with", "chatterbox-tts", "--with", "setuptools<81"]
    REFERENCE_TEXT = (
        "Good evening. We have your telemetry on the screen now, and everything looks steady. "
        "Take your time, check the numbers, and tell us when you are ready to carry on."
    )
    roles = {
        "control": {"voice": "default", "exaggeration": 0.4, "cfg": 0.5},
        "narrator": {"voice": "af_heart", "exaggeration": 0.5, "cfg": 0.4},
        "solkin": {"voice": "am_onyx", "exaggeration": 0.3, "cfg": 0.3},
    }
    candidates = {
        "control": {
            name: {"voice": name, "exaggeration": 0.4, "cfg": 0.5} for name in ["default", "am_michael", "bm_george"]
        },
        "narrator": {
            name: {"voice": name, "exaggeration": 0.5, "cfg": 0.4} for name in ["default", "af_heart", "bf_emma"]
        },
    }
    _model = None

    def signature(self, setting: dict) -> str:
        return f'chatterbox:{setting["voice"]}|{setting["exaggeration"]}|{setting["cfg"]}'

    def model(self):
        if self._model is None:
            import torch
            from chatterbox.tts import ChatterboxTTS

            self._model = ChatterboxTTS.from_pretrained(device="mps" if torch.backends.mps.is_available() else "cpu")
            self._default = self._model.conds
        return self._model

    def reference(self, voice: str) -> pathlib.Path:
        out = CACHE / "refs" / f"{voice}.mp3"
        if not out.exists():
            out.parent.mkdir(parents=True, exist_ok=True)
            # Kokoro needs its own environment: the two disagree about numpy
            command = ["uv", "run", "--no-project", *Kokoro.uv, "python", "-B", __file__, voice, str(out)]
            subprocess.run(command, check=True)
        return out

    async def record(self, text: str, setting: dict, out: pathlib.Path) -> None:
        import torch

        model = self.model()
        # the same take each time the same line is recorded
        torch.manual_seed(int(hashlib.sha256(text.encode()).hexdigest()[:8], 16))
        options = {"exaggeration": setting["exaggeration"], "cfg_weight": setting["cfg"]}
        if setting["voice"] == "default":
            model.conds = self._default
        else:
            options["audio_prompt_path"] = str(self.reference(setting["voice"]))
        write_mp3(model.generate(text, **options).cpu().numpy(), model.sr, out)


class ElevenLabs:
    uv = ["--with", "numpy"]
    MODEL = "eleven_multilingual_v2"  # 1 credit per character
    # Default voices; the free plan cannot use Voice Library voices by API.
    VOICES = {
        "george": "JBFqnCBsd6RMkjVDRZzb",
        "brian": "nPczCjzI2devNBz1zQrb",
        "daniel": "onwK4e9ZLuTAKqWW03F9",
        "eric": "cjVigY5qzO86Huf0OWal",
        "sarah": "EXAVITQu4vr4xnSDxMaL",
        "matilda": "XrExE9yKIg1WjnI4C7aC",
        "alice": "Xb7hH8MSUJpSbSDYk0k2",
    }
    # Any other voice: put its id from elevenlabs.io in voices.json as "voice".
    roles = {
        "control": {"voice": "brian", "stability": 0.5, "speed": 1.0},
        "narrator": {"voice": "matilda", "stability": 0.6, "speed": 0.92},
        "solkin": {"voice": "george", "stability": 0.8, "speed": 0.75},
    }
    candidates = {
        "control": {
            name: {"voice": name, "stability": 0.5, "speed": 1.0} for name in ["brian", "eric", "daniel", "george"]
        },
        "narrator": {
            name: {"voice": name, "stability": 0.6, "speed": 0.92} for name in ["matilda", "sarah", "alice", "george"]
        },
    }

    def signature(self, setting: dict) -> str:
        return f'elevenlabs:{setting["voice"]}|{self.MODEL}|{setting["stability"]}|{setting["speed"]}'

    def ready(self) -> str:
        return "" if os.environ.get("ELEVENLABS_API_KEY") else "set ELEVENLABS_API_KEY to use elevenlabs"

    async def record(self, text: str, setting: dict, out: pathlib.Path) -> None:
        body = {
            "text": text,
            "model_id": self.MODEL,
            "voice_settings": {"stability": setting["stability"], "similarity_boost": 0.75, "speed": setting["speed"]},
        }
        url = f'https://api.elevenlabs.io/v1/text-to-speech/{self.VOICES.get(setting["voice"], setting["voice"])}?output_format=pcm_24000'
        headers = {"xi-api-key": os.environ["ELEVENLABS_API_KEY"], "Content-Type": "application/json"}
        request = urllib.request.Request(url, data=json.dumps(body).encode(), headers=headers)
        with urllib.request.urlopen(request, timeout=60) as response:
            pcm = response.read()
        import numpy as np

        write_mp3(np.frombuffer(pcm, dtype="<i2") / 32768.0, 24000, out)


BACKENDS = {"edge": Edge(), "kokoro": Kokoro(), "qwen": Qwen(), "chatterbox": Chatterbox(), "elevenlabs": ElevenLabs()}
ROLES = ["control", "narrator", "solkin"]
CONFIG = pathlib.Path(__file__).resolve().parent / "voice_refs" / "voices.json"


def cast() -> dict:
    """role -> {"engine", "setting"}: who says what."""
    config = json.loads(CONFIG.read_text(encoding="utf-8"))
    out = {}
    for role in ROLES:
        entry = config.get(role, {})
        name = os.environ.get("VOICE_BACKEND") or entry.get("engine", "kokoro")
        if name not in BACKENDS:
            raise SystemExit(f"unknown voice engine {name!r}: one of {', '.join(BACKENDS)}")
        setting = dict(BACKENDS[name].roles[role])
        if entry.get("voice") and name == entry.get("engine"):
            setting["voice"] = entry["voice"]
        out[role] = {"engine": name, "setting": setting}
    return out


if __name__ == "__main__":
    # Chatterbox's reference clips: voice_backends.py <kokoro voice> <out.mp3>
    voice, path = sys.argv[1:]
    asyncio.run(BACKENDS["kokoro"].record(Chatterbox.REFERENCE_TEXT, {"voice": voice, "speed": 1.0}, pathlib.Path(path)))
