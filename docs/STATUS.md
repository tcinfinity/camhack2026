# Status — Last Signal

Updated: 2026-11-28 (after PRs #1–#71; 290 tests on main; Godot 4.7.2; tag demo-v0.4)

## Milestones

Change brief CB-001 (approved 2026-11-28) adds the rows marked CB. The demo path comes first; cut order if time runs short: CB-5b → CB-1b → the rest.

| # | Milestone | Owner | PRs | State |
|---|---|---|---|---|
| M0–M6 | Original demo path | A, B, C | #2–#49 | done by tests, bots and captures; not played by hand |
| CB-0 | CB-001 contracts, stubs, fonts, design refs | Lead | #50 | done |
| CB-1a (M2.5) | Camera tiers Mk I–IV, lighting rig, sky, F8 | A | #53, #56, #61, #70 | done by tests and captures (Run at Mk I, II, IV seen; Mk III not looked at) |
| CB-1b | Tier extras: Mk III polish, heat haze, camera upgrade branch, Echo fakes | A | – | not started; second to cut |
| CB-3 | Dirt road, lane guides, terrain, canyon walls, Mk IV-ready models, Run Mk I→II | B | #52, #55, #60, #62, #67 | done by tests and captures. Left: falling-rock shadow on bumps and volcano position (review #66) |
| CB-4 | HUD restyle to 06/07 | D | #58, #69 | link block, in-flight rows, status, radio, banner, notifications, tracker, telemetry tag done. Left: objective block, loss-of-signal restyle |
| CB-5a | Mining hazards, `abort` / `retreat`, sensor blocks, sites, Deep Canyon | C | #54, #57, #59, #63, #68 | done; acceptance (survive a quake with no input) met by test |
| CB-5b | Second playable site | C | – | not started; first to cut |
| M6.5 | Holographic globe, Title → Globe → missions | A | #65, #71 | done: in the flow, Deep Canyon marked explored after Mining |
| M7 | Upgrade shop, boss (Solkin encounter merged, flag off) | – | #29 | not planned |

Tags: `demo-v0.1` … `demo-v0.4` (`64867ea`: CB-001 look, restyled HUD, globe in the flow; automated demo 126.7 s, no errors).

## Blockers

None. Nobody has played the game by hand yet; Timothy's playtest is still the gate for feel.

Open question for Timothy: the packet strip. Green/red dots (his request) or cyan/amber arrowheads (CB-001, image 06)? Dots stay until he says.

## Next 3 tasks per worker

- **A:** (1) Fixes from the playtest. (2) CB-1b extras if time allows. (3) README and DEMO_SCRIPT refresh for the globe and tiers.
- **B:** (1) Falling-rock shadow above the bumps; volcano off the road axis (review #66). (2) Launch under the new lighting if time allows. (3) Fixes from the playtest.
- **C:** (1) Fixes from the playtest in Mining. (2) CB-5b second site only if asked. (3) Free for reviews.
- **D:** (1) `HUD.set_objective` block. (2) Loss-of-signal screen restyle. (3) Then released.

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
- [ ] Played start to finish by a person
