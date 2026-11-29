# Last Signal

CamHack 2026 · theme: **Out of Sync**.

You are mission control on Earth, driving a rover on Mars. Every order takes time to arrive, so you steer for where things will be. Launch from Earth, cross an asteroid field, land in a dust storm, then work from a base: endless prospecting runs for ore and layered deep digs by sonar, steered by hand at first and programmed with blocks later.

[![Watch the trailer](docs/media/trailer-preview.webp)](https://www.youtube.com/watch?v=Qpp0Pt0hEuA)

**[▶ Watch the trailer](https://www.youtube.com/watch?v=Qpp0Pt0hEuA)** (15 s, with sound) · **[⬇ Download the game](../../releases/latest)** (macOS, Windows, Linux)

## Gameplay

| Surface run: steer ahead of the delay | Deep dig: order the drill ahead, by sonar |
|---|---|
| ![Surface run](docs/media/surface-run.webp) | ![Deep dig](docs/media/mining.webp) |
| **The chase: lead it into the strike** | **Final boss: The Silence** |
| ![Chase](docs/media/chase.webp) | ![Final boss](docs/media/final-boss.webp) |

## Sites

Each site has its own ground, hazards and ores. The surface run above is on Deep Canyon.

| Plains of Dust | Polar Rim | Ash Ridge |
|---|---|---|
| ![Surface run on the Plains of Dust](docs/media/site-plains-of-dust.webp) | ![Surface run on the Polar Rim](docs/media/site-polar-rim.webp) | ![Surface run on Ash Ridge](docs/media/site-ash-ridge.webp) |
| Open rippled dunes. Iron and water ice, with the first lumenite and vantrium | Snow, and ice patches that make the rover slide. Mostly water ice, with areite | Lava rivers and erupting volcanoes. The only surface solite |

## Building from source

The video is live by default and only commands are delayed (`Tuning.FEED_DELAY = 0`; F9 changes it in play).

Godot 4.7.2, GDScript only.

### Run

```sh
tools/godot.sh --path .                                    # the game, from the splash
tools/godot.sh --path . --fullscreen -- --demo             # the short presentation version
tools/godot.sh --path . -- --demo --autoplay               # the demo plays itself (about 3 minutes)
tools/godot.sh --path . res://missions/run/Run.tscn        # one scene alone
tools/check.sh                                             # import + tests + headless boot (what CI runs)
```

`tools/godot.sh` uses `$GODOT`, then `~/Applications/Godot-4.7.2.app`, then `godot` on the PATH, then `/Applications/Godot.app`.

### `--demo`

Shorter missions, cards continue by themselves, New Game is selected on the splash, and the surface run banks and returns by itself if you do not. The flow is splash → launch → card → landing → globe → loadout → run → results → globe → loadout → dig → results → end card.

### Flags (after `--`)

| Flag | Does |
|---|---|
| `--demo` | the presentation version |
| `--autoplay` | the game plays itself |
| `--mission=<id>` | start at `launch`, `landing`, `run`, `dig` or `mining` (`run` here is the old story run, `mining` is no longer in the flow) |
| `--step=<step>` | start at any step of the flow, e.g. `globe`, `loadout`, `results:dig` |
| `--dev-panel` | open the dev panel at start |
| `--run-echo` | turn on the Echo Hurler in prospecting runs |

Scenes that run alone: `res://base/Base.tscn`, `res://bosses/MirrorArena.tscn`, `res://combat/CombatDemo.tscn`, `res://enemies/HurlerDemo.tscn`, `res://cutscenes/CutsceneDemo.tscn`, `res://cutscenes/CliffhangerDemo.tscn`, `res://mechanics/surfaces/IceDemo.tscn`.

## Controls

| Where | Keys |
|---|---|
| Menus, cards, loadout, results | **Space** to continue; mouse |
| Countdown and Mars burn | hold **Space**; **Enter** skips the ascent cutscene |
| Asteroid field | **W A S D** steer |
| Mars approach | **W / S** raise / lower the periapsis |
| Landing | **W A S D** tilt, **Space / Shift** throttle up / down, **E** cut engines, **Enter** skips the entry cutscene |
| Globe | drag to rotate, scroll to zoom, click a site; **Space** surface run, **G** deep dig (once a run has found a deposit), **Esc** close |
| Surface run | **W / S** speed, **A / D** lane, **Space** jump, **E** power-up, **B** bank, **R** return |
| Deep dig | drag blocks, **UPLOAD**, "Simulate on mapped area" |
| Anywhere | **Esc** settings (graphics, frame rate, volume) |

The arrow keys work as well as W A S D.

### Developer keys

| Key | Action |
|---|---|
| **Shift+Enter** / F1 | skip the current mission or screen |
| `` ` `` or `§` | dev panel (delay, video delay, camera, skip, blackout, refill hull, glitch) |
| **−** / **=** | delay multiplier down / up by 0.1 (×1.0 is the game as designed; it stays until changed) |
| F2 / F3 | delay −/+ 0.5 s |
| F4 | blackout |
| F5 | show the true position |
| F6 | force a stream glitch |
| F7 | falling rock |
| F8 | camera tier Mk I → IV |
| F9 | video delay 0 → 0.5 → 2.0 s |

## Where things are

- `docs/pitch/`: the [3-minute demo script](docs/pitch/demo-script.md) and the [pitch](docs/pitch/pitch.md).
- `agent-build-prompt.md`: the product brief. `docs/change-briefs/`: approved changes, CB-001 to CB-005; the newest wins.
- `docs/CONTRACTS.md`: the shared APIs. `autoload/Link.gd` is the delay engine; `autoload/Tuning.gd` holds every number.
- `docs/STATUS.md`: milestones and what is left. `DECISIONS.md`: decisions and assumptions.
- `docs/design/`: look and HUD references.
- `AGENTS.md`: rules for the agents working on this repo.

## Releasing

`tools/release.sh v0.2.0` tags `origin/main`; GitHub Actions builds the three downloads and publishes the release. Or on GitHub: **Actions → release → Run workflow**. Release notes come from `docs/release-notes.md`.

`tools/media.sh` re-records the clips above (needs ffmpeg).
