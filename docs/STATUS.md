# Status — Last Signal

Updated: 2026-11-28 (after PRs #1–#21; 149 tests on main)

## Milestones

| # | Milestone | Owner | PRs | State |
|---|---|---|---|---|
| B | Bootstrap: skeleton, contracts, stubs, CI | Lead | – | done |
| M0 | PS1 pipeline, capture | A | #4 | **done** |
| M1 | Link + tests + drive-a-cube scene | A | #5, #10 | merged; "delay feels right" needs Timothy's playtest |
| M2 | HUD components (§4) | A | #7, #12, #16, #20 | **done by capture**: every §4 component exists; all four acceptance checks seen in captures |
| M3 | Run to the Mine | B (C on power-ups) | #3, #9, #11, #13, #17 | merged except power-ups (#18, in progress) and stream glitches (A, in progress) |
| M4 | Launch tutorial | B | #21 | liftoff and climb merged. Left: asteroid field, true-position helper, end card |
| M5 | Mining + block editor + blackout | C | #2, #8, #14, #19 | **done**: both acceptance checks pass in tests and captures |
| M6 | Flow, story cards, radio, demo mode | A | – | next after GlitchFX |
| M7 | Stretch (shop, boss) | – | – | not planned for the demo |

## Blockers

None. Workers run on Opus 5.5 (high effort). No second-model reviewer; the lead reviews alone. Godot stays on 4.6.1 until Timothy decides on an upgrade (4.7.2 is the latest stable). Nobody has played the game by hand yet.

## Next 3 tasks per worker

- **A:** (1) GlitchFX (small). (2) M6 Main flow, story cards, intro stub, end cards. (3) Demo-mode timing pass over the whole flow.
- **B:** (1) Launch asteroid field, hull and checkpoint. (2) True-position helper that turns off with the radio line. (3) Launch end card data and demo length.
- **C:** (1) Finish Run power-ups (#18). (2) Mining polish from playtest feedback. (3) Free for integration fixes.

## Demo-path checklist (`--demo`)

- [ ] Title → Launch starts
- [ ] Launch completable, true-position helper turns off with the radio line
- [ ] Story card → Run
- [x] Run completable in ~40 s (demo), markers on the road, falling rock dodgeable (bot test; not yet by hand)
- [ ] Story card → Mining
- [x] Program upload works, late highlight visible (capture)
- [x] Blackout: banner, LOS screen, rockfall; `if rock ahead` survives, blind program crashes (tests and captures)
- [ ] End card, no errors in the log
- [ ] Whole run about 2 minutes
