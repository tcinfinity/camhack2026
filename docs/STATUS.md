# Status — Last Signal

Updated: 2026-11-28 (after PRs #1–#41; 203 tests on main; Godot 4.7.2; tag demo-v0.2)

## Milestones

| # | Milestone | Owner | PRs | State |
|---|---|---|---|---|
| B | Bootstrap: skeleton, contracts, stubs, CI | Lead | – | done |
| M0 | PS1 pipeline, capture | A | #4 | **done** |
| M1 | Link + tests + drive-a-cube scene | A | #5, #10 | **done** by tests; "delay feels right" needs Timothy |
| M2 | HUD components (§4) | A | #7, #12, #16, #20 | **done** by capture |
| M3 | Run to the Mine | B, C | #3, #9, #11, #13, #17, #18, #23, #25 | **done** by tests and capture (bot: 0 hits, 42.7 s in demo) |
| M4 | Launch tutorial | B | #21, #24, #26, #28 | **done** by tests and capture |
| M5 | Mining + block editor + blackout | C | #2, #8, #14, #19 | **done** by tests and capture |
| M6 | Flow, story cards, radio, demo mode | A | #27, #30 | **done**: automated demo run 122.9 s game time, no errors |
| M7 | Stretch | B | #29 | Solkin encounter merged behind `solkin_encounter` (off). Shop and boss not planned |

Tagged `demo-v0.1` at `ef3de0e` and `demo-v0.2` at `7016851` (Godot 4.7.2, letterboxed feed for 16:10, Run review fixes, presenter script in `docs/DEMO_SCRIPT.md`).

## Blockers

None. **Nobody has played the game by hand yet**: every check above is a test, a bot or a screenshot. Timothy's playtest is the next gate.

Godot is 4.7.2. The demo screen is Timothy's MacBook (16:10), so the feed letterbox fix (Worker A) is needed before the demo.

## Next 3 tasks per worker

- **A:** (1) Show `shield_armed` in the status panel. (2) Remove the black rectangle beside falling-rock chips. (3) Fixes from the Launch and flow review and from the playtest.
- **B:** (1) Fixes from the Launch and flow review. (2) Fixes from the playtest. (3) Run balance once `DOWNLINK_SCALE` is decided.
- **C:** (1) Launch and flow review (GitHub issue). (2) Fixes from the playtest in Mining. (3) Free for integration fixes.

## Demo-path checklist (`--demo`)

Checked by the automated run (`tools/godot.sh --path . -- --demo --autoplay`), not yet by a person.

- [x] Title → Launch starts
- [x] Launch completable, true-position helper turns off with the radio line
- [x] Story card → Run
- [x] Run completable in ~40 s (demo), markers on the road, falling rock dodgeable
- [x] Story card → Mining
- [x] Program upload works, late highlight visible
- [x] Blackout: banner, LOS screen, rockfall; `if rock ahead` survives, blind program crashes
- [x] End card, no errors in the log
- [x] Whole run about 2 minutes (122.9 s)
- [ ] Played start to finish by a person
