# The words of the game

Every line that is spoken, and the story text around it, is written in these
files. Edit the words between the quotes; leave the ids (the names on the left) alone.

| To change | Edit |
|---|---|
| Houston on the radio, including cutscene voice lines (`cs_…`) and the countdown | `story/radio.json` |
| The tutorial's pause-and-teach instructions | `story/teach.json` |
| The tagline and the intro title card | `story/titles.json` |
| Story cards between missions | `story/cards.json` |
| What the Solkin say | `levels/run_01.json` → `message` |
| Cutscene captions (shown only, never spoken) | `story/cutscenes/*.json` → `subtitles` |

## Adding lines

Put new radio and teach lines in your own area's file, so two people's changes
don't collide: `story/radio/<area>.json` and `story/teach/<area>.json` (for
example `story/radio/run.json`). Same format as the main file:

```json
{
	"run_teach_bank": {"text": "Stop on the pad to bank your haul.", "audio": ""}
}
```

All of them are read together with `radio.json` and `teach.json`. Each id must
be used only once across them; a repeat fails the tests. To change an existing
line, search `story/` for its id.

## Shown text and spoken text

- `"text"` is what appears on screen.
- `"speak"` is optional: what the voice says instead. Use it when the voice
  should say more than fits on screen, or trips up on the written form
  (`"text": "Five…", "speak": "Five."`). Without it, `text` is read as written.
- Story cards use other names: `"lines"` is the page on screen and `"spoken"`
  is what the narrator says over it.
- The Solkin have only `message`, which is both.

## After an edit, re-record

```sh
tools/voice.sh
```

It records only the lines that are new or changed. `tools/voice.sh --dry-run`
lists them without recording. Until then a changed line still plays its old
recording, and a new one is silent. Add `--prune` to delete clips no line uses.

`audio/voice/manifest.json` is written by that command: don't edit it.
Voices and speeds are set per role in `tools/voice_backends.py`.
