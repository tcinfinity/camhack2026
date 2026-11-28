# Status — Last Signal

Updated: 2026-11-28 (after PRs #1–#86; 321 tests on main; Godot 4.7.2; tag demo-v0.5)

## Milestones

Change brief CB-001 (approved 2026-11-28) adds the rows marked CB. The demo path comes first; cut order if time runs short: CB-5b → CB-1b → the rest.

| # | Milestone | Owner | PRs | State |
|---|---|---|---|---|
| M0–M6 | Original demo path | A, B, C | #2–#49 | done by tests, bots and captures; not played by hand |
| CB-0 | CB-001 contracts, stubs, fonts, design refs | Lead | #50 | done |
| CB-1a (M2.5) | Camera tiers Mk I–IV, lighting rig, sky, F8 | A | #53, #56, #61, #70 | done by tests and captures (Run at Mk I, II, IV seen; Mk III not looked at) |
| CB-1b | Tier extras: Mk III polish, heat haze, camera upgrade branch, Echo fakes | A | – | not started; second to cut |
| CB-3 | Dirt road, lane guides, terrain, canyon walls, Mk IV-ready models, Run Mk I→II | B | #52, #55, #60, #62, #67, #73, #76, #80 | done by tests and captures |
| CB-4 | HUD restyle to 06/07 | D | #58, #69, #81, #82 | done: every block restyled, objective block, loss-of-signal restyle; missions call `set_objective` (#83, #84) |
| CB-5a | Mining hazards, `abort` / `retreat`, sensor blocks, sites, Deep Canyon | C | #54, #57, #59, #63, #68 | done; acceptance (survive a quake with no input) met by test |
| CB-5b | Second playable site | C | – | not started; first to cut |
| M6.5 | Holographic globe, Title → Globe → missions | A | #65, #71 | done: in the flow, Deep Canyon marked explored after Mining |
| M7 | Upgrade shop, boss (Solkin encounter merged, flag off) | – | #29 | not planned |

Tags: `demo-v0.1` … `demo-v0.5` (`5df8bf1`: full CB-001 look, dev panel, easier Run delay; automated demo 125.8 s, no errors).

## Blockers

None. Timothy has started playtesting: first feedback was that it is very hard, so Run's delay is now 1.0 → 1.6 s and there is a dev panel (` or §) with a live delay slider.

Open question for Timothy: the packet strip. Green/red dots (his request) or cyan/amber arrowheads (CB-001, image 06)? Dots stay until he says.

## Next 3 tasks per worker

All four workers are idle and waiting for playtest feedback. Not started, and only on Timothy's say-so: CB-1b tier extras, CB-5b second site.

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
- [x] Whole run about 2 minutes (126.7 s with the globe; CB-001 allows 2–2.5 minutes)
- [ ] Played start to finish by a person (in progress: Timothy)
