# Status — Last Signal

Updated: 2026-11-28 (after PRs #1–#13; 101 tests on main)

## Milestones

| # | Milestone | Owner | PRs | State |
|---|---|---|---|---|
| B | Bootstrap: skeleton, contracts, stubs, CI | Lead | – | done |
| M0 | PS1 pipeline, capture | A | #4 | **done** |
| M1 | Link + tests + drive-a-cube scene | A | #5, #10 | merged; "delay feels right" needs Timothy's playtest |
| M2 | HUD components (§4) | A | #7, #12 | panels, notifications, banner, radio, telemetry tag, audio merged. Left: tracker, loss-of-signal screen |
| M3 | Run to the Mine | B | #3, #9, #11, #13 | core, markers, slopes, hazards, ore, checkpoints, falling rock, volcano, dust storm merged. Left: crates and dressing, power-ups, glitches (A) |
| M4 | Launch tutorial | B | – | queued after M3 |
| M5 | Mining + block editor + blackout | C | #2, #8 | interpreter, grid, levels 4a–4c, upload merged. Left: block editor, 4c blackout and rockfall |
| M6 | Flow, story cards, radio, demo mode | A | – | queued after M2 |
| M7 | Stretch (shop, boss) | – | – | not planned for the demo |

## Blockers

None. Workers run on Opus 5.5 (high effort). No second-model reviewer; the lead reviews alone. Godot stays on 4.6.1 until Timothy decides on an upgrade (4.7.2 is the latest stable).

## Next 3 tasks per worker

- **A:** (1) Tracker with falling-rock case and edge arrows. (2) Loss-of-signal screen. (3) GlitchFX, then M6 flow and story cards.
- **B:** (1) Supply crates and landscape dressing. (2) Power-ups. (3) Launch tutorial (M4).
- **C:** (1) Block editor with drag and drop and late highlight. (2) 4c blackout, rockfall and radio line. (3) Demo-mode pass on mining (about 50 s).

## Demo-path checklist (`--demo`)

- [ ] Title → Launch starts
- [ ] Launch completable, true-position helper turns off with the radio line
- [ ] Story card → Run
- [ ] Run completable in ~40 s (demo), markers on the road, falling rock dodgeable
- [ ] Story card → Mining
- [ ] Program upload works, late highlight visible
- [ ] Blackout: banner, LOS screen, rockfall; `if rock ahead` survives, blind program crashes
- [ ] End card, no errors in the log
- [ ] Whole run about 2 minutes
