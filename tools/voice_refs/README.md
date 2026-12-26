# Voices

`voices.json` says who speaks for each role. Edit it, then run `tools/voice.sh`.

| To get | In `voices.json` |
|---|---|
| A Houston accent, free, on a Mac with Apple silicon | `"control": {"engine": "qwen", "voice": "houston-engineer"}` |
| An ElevenLabs voice | `"control": {"engine": "elevenlabs", "voice": "<voice id>"}`, with `ELEVENLABS_API_KEY` set |
| The voice the game had before | `"control": {"engine": "kokoro"}` |
| Yourself | run `tools/record.sh`; your takes are kept whatever this file says |

The `.wav` clips are the voices of the `qwen` engine. They were made by
Qwen3-TTS-12Hz-1.7B-VoiceDesign (Apache-2.0) from these descriptions, so no real
person was copied:

- **houston-engineer**: male, about forty, native of Houston, soft Gulf Coast accent; alert, level, like a CAPCOM reading procedures.
- **houston-veteran**: male, late fifties, light Texas drawl; calm, dry, slightly gravelly.
- **houston-woman**: female, mid forties, east Texas; steady and wry.
