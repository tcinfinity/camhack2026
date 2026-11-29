# Status — Last Signal

Updated: 2026-11-29 ~14:25, for the submission (`main` at #321). "Done" means by tests, soaks or captures; much of it has not been played by a person.

Earlier milestone tables (CB-002 to CB-004) are in this file's git history. Pitch: `docs/pitch.md`. How to play: `docs/PLAYING.md`. Review of the demo: `docs/reviews/demo-review-2026-11-29.md`.

## In the game

- **Flow:** splash with five save slots → Earth launch → asteroid field → Mars approach and orbit → dust-storm landing → base arrival → hub (globe) → loadout → surface run or deep dig → results → hub.
- **Delay engine** (`autoload/Link.gd`) under every mission; live video by default, orders late. The delay is shown on screen.
- **Surface runs:** endless prospecting, scooping, uplink pads, craters and jagged ridges, ice, aimed asteroids, a cannon on F once armed, and an Echo miniboss.
- **Chase:** the Echo behind, nine-second Earth missiles by lane.
- **Deep dig:** layered top-down digs with manual control or block programs, sonar, gated layers, a taught first cave dig, a new HUD (#294, #305, #320).
- **Background digging:** a program repeats while you play other missions (#308).
- **Base:** buildings complete at once; story-locked ones are hidden (#295). Prerequisite tree on UPGRADES (#321), goal card with step-by-step help (#316).
- **Story:** chapters, voiced lines (recorded locally), cutscenes, Earth shipments and orbital weapons, the final fight The Silence from the globe, epilogue (#232, #284).
- **Look and sound:** graphics levels Low to Ultra, real Earth on the splash and launch, green Solkin, battle music for the final boss.
- **Tools:** dev panel with add-resources (#304), headless demo and full-game soaks.

## Demo (`--demo`)

- On `main`: cut for a 3-minute slot (#303), 171.2 s of game time, ending on the ridge cliffhanger.
- Open PR #317: asteroid field → landing → surface run → chase → ridge → a short cut of The Silence → "To be continued"; 148.2 s.

## Not in the game

- `--present` mode (planned).
- The Mirror boss: the arena exists but nothing in the game opens its dead zone.
- The history-replay reveal and cargo escort (CB-003).
- Packaged builds and a trailer: open PR #318.

## Known issues

- Dig HUD: the command queue overlaps other chrome. Being fixed.
- The leak warning at exit has grown from 2 to 5.
- The full soak (`--full --autoplay --soak`) does not cover AutoDig.
- CI is timing out (10-minute limit in `.github/workflows/ci.yml`); merges rely on the lead's local run of the full suite.
- `docs/DEMO_SCRIPT.md` predates the new demo order; use `docs/pitch.md`.
- `docs/CONTRACTS.md` still gives `BUILD_COMPLETES_AFTER_RUNS` as 1; it is 0.
- Not verified: audio levels, frame rate on an idle machine, and a person playing the final demo cut start to finish.

## Next

1. A person plays `--demo` from splash to end card, with sound, against a clock.
2. Merge or drop #317, then match `docs/pitch.md` to what is on `main`.
3. Fix the known issues above.
