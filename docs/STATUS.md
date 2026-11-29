# Status — Last Signal

Updated: 2026-11-29, after CB-004 (main `c900818`, tagged `demo-v0.9`; 830 tests; `--demo` ends with the chase and the cliffhanger)

## Milestones

CB-002 (approved 2026-11-28) re-plans everything not yet started around a new demo path (CB-004 has since replaced its ending). `demo-v0.5` is the fallback build (old flow). Rows marked ★ are on the 3-minute demo path.

| # | Milestone | Owner | State |
|---|---|---|---|
| M0–M6, CB-001 | Delay engine, HUD, camera tiers, Run, Launch tutorial, top-down Mining, globe, flow | A–D | done by tests and captures (PRs #2–#86); Timothy has started playtesting |
| CB2-0 | CB-002 contracts, stubs (Economy, Loadout, RunState, SiteRegistry, SaveGame, HUD.teach, Link command states), data tables | Lead | done (#88) |
| CB2-1 ★ | Link command states hardened; splash (New Game · Load) and one autosave slot; new flow: splash → launch → landing → hub → loadout → run or dig → results → hub | A | done (#90, #94, #99, #105, #113, #114); landing wired (#118) |
| CB2-2 ★ | HUD: command status light, `HUD.teach` pause-and-teach overlay, BANKED / UNBANKED and cargo, dig status keys | D | done (#89, #101, #102, #112) |
| CB2-3 ★ | Earth launch: pad at dawn, countdown, hold Space, fire and smoke, short cut to orbit, TMI burn with gauge | E (new) | done (#100, #110) |
| CB2-4 ★ | Tutorial field slowed to half speed and density, delay 0.2 → 1.0 s, four teach beats, status light in use | B | done (#92) |
| CB2-5 ★ | Dust-storm landing: nose camera, flames, tilt, throttle, cutoff under 0.8 s delay; soft, hard and crash outcomes | E | done (#115, #118, #126) |
| CB2-6 ★ | Prospecting runs: endless chunk generation with a difficulty curve, scooping and rich patches, cargo bar, uplink pads, `bank` and `return`, unbanked loss with the explicit warnings | B | done (#95, #103, #107) |
| CB2-7 ★ | Loadout screen (Scrap Bot always free, cost, risk warning) and results screen with sieving breakdown and yield tables | D (screens), C (yields) | done (#93, #106, #111) |
| CB2-8 ★ | Deep dig per image 10: side-on grid, strata, sonar-only visibility, radio shadow at 80 m, real dig times, editor restyle and new blocks, simulate on mapped area, echo probe | C | demo slice done (#91, #98, #104, #108) |
| CB2-9 | Story run: the authored run shortened to ~60 s with the Solkin encounter on, introducing scooping and banking | B | after CB2-6 |
| CB2-10 | Site discovery by distance with pity timer, "?" on the globe, unlock by total distance | B (rolls), A (globe) | after CB2-6 |
| CB2-11 | Upgrades at the hub (Comms, Autonomy, Sensors, Materials, Refinery, dig branches); chassis beyond Prospector; modules | A, D | last |
| CB2-12 | Dig extras: other consumables, ×2 speed, hazards (gas, cave-in, heat, magma), dig upgrades | C | after CB2-8 |
| CB2-13 | Launch extras: staging and max-Q beats, Mars orbit insertion, entry cutscene; load slots and settings | E, A | last |

Dropped behind CB-002: CB-001 tier extras (CB-1b) and the second top-down mining site (CB-5b). The top-down Mining mission stays in the repo, off the demo path.

Cut order if time runs short: CB2-10, then CB2-11, then CB2-13, then CB2-12, then CB2-9 (the demo can go straight to a prospecting run).

Tags: `demo-v0.1` … `demo-v0.5` (`5df8bf1`, old flow), `demo-v0.6` (`99067b7`, CB-002 flow without the landing), `demo-v0.7` (`a695cdc`, with the landing), `demo-v0.8` (`0292398`), `demo-v0.9` (`c900818`, CB-004 chase ending).

## CB-003 (adopted 2026-11-29; behind the demo path)

Checked on `origin/main` `c900818`. "Done" means by tests or captures, not yet by a person.

| WS | What | Owner | State | On main | Missing |
|---|---|---|---|---|---|
| CB3-0 | Contracts, stubs, `FEED_DELAY`, delay modes | Lead (via A) | done | #133, #136, #144; `test_cb003_contracts.gd`, `test_link_modes.gd`, `test_feed_delay.gd` | |
| WS-1 | Base diorama and buildings | wave 1 | done (gaps) | #132, #137, #143, #152; on the hub with LOGISTICS (#164); builds complete after runs (#157); loadout weapons and locks, refinery tiers count (#167, #185); `test_base_*.gd`, `test_hub_*.gd` | buildings are built in Godot, not exported glTF; the Comms tier does not thicken the packet line; plot limits and weapon prices are placeholders |
| WS-2 | Combat and weapons | wave 1 | partly | #129, #140; armoury weapons in the loadout (#167); `test_combat.gd`, `test_hub_loadout_weapons.gd` | a fitted weapon does nothing in a run (nothing in `missions/` or `enemies/` calls `Combat`); nothing spends Earth missiles |
| WS-3 | Story and cutscenes | wave 1 | partly | #134, #139, #148, #150; NEXT on the globe (#164, hidden in `--demo` #185); chapter cutscenes play once at the hub (#188); `test_story.gd`, `test_chapter_cutscenes.gd` | only `first_solkin`, `first_echo` and `cliffhanger` exist (no `mirror_intro`, `the_jammer`, `the_silence`) |
| WS-4 | Ice, Polar Rim, water | wave 1 | partly | #138, #145; ice in the run (#155); the plant makes propellant after each run (#179); `test_surfaces*.gd`, `test_run_ice.gd`, `test_water_after_run.gd` | no `ice_tyres` module to fit; no manual water control; `unlocked_polar_rim_survey` is read by no code |
| WS-5 | Echo minibosses | wave 2 | partly | #149, #153; `test_echo_hurler.gd`, `test_echo_encounter.gd` | behind flag `echo_hurler` (off); cannon is not `Combat` |
| WS-6 | Earth logistics | wave 2 | partly | #146; panel on the hub (#164); shipments advance after runs (#157); `test_shipments*.gd` | no history-replay reveal; cargo escort (optional) not started |
| WS-7 | Bosses and The Silence | last | partly | Mirror rules and dead zones (#156), Mirror arena (#162); `test_bosses*.gd` | no way in from the game: nothing calls `open_dead_zone` or opens `MirrorArena.tscn`, and the globe draws no dead zone; The Silence not started |
| WS-8 | Graphics pipeline and GPU roadmap (section 8) | backlog | not started | Blender scripts only (`tools/blender/`) | no milestone blocks on it |

### Acceptance checks

| # | Check | State | Evidence and gap |
|---|---|---|---|
| 1 | Base matches image 11; Armoury build unlocks the cannon in the loadout | done (likeness not judged) | `test_base_diorama.gd`, `test_base_card.gd`, `test_hub_loadout_weapons.gd` `test_a_built_armoury_puts_the_rover_cannon_in_the_loadout`; `docs/captures/feat-base-diorama/`. The cannon cannot yet be fired in a run |
| 2 | Upgrade with a missing building shows the exact requirement | done | UPGRADES tab (`test_base_card.gd`) and loadout (`test_hub_review_173.gd` `test_the_loadout_locks_what_has_no_building`); owned items stay usable |
| 3 | Ice defers to the exit, fair exits, ice tyres, ice → water → propellant | partly | `test_surfaces.gd`, `test_run_ice.gd`, `test_water_after_run.gd`; no ice tyres module |
| 4 | Shipment returns missiles; first canister triggers the history replay | partly | `test_shipments.gd` (transit, missiles, doomed canister); history replay not built |
| 5 | Every weapon lands at d + f + t_flight with a correct marker | done (arena demo) | `test_combat.gd` `test_hit_lands_at_lead_time_with_live_and_delayed_feed`, `test_auto_turret_has_no_delay_at_all` |
| 6 | Boulder dodged by lane, trench or timed DIG; warnings ≥ d + f + 1.5 s | done (demo and flag only) | `test_echo_hurler.gd`; `HazardDirector` gives d + f + 2 |
| 7 | Dead zone on the globe, Houston line, The Mirror, cleared on defeat | partly | `test_bosses.gd`, `test_bosses_arena.gd` (`test_autoplay_beats_the_mirror_and_the_link_returns`); no globe overlay, arena not reachable |
| 8 | Final boss: readiness list, phase 3, `0.0s · IN SYNC` | not started | only the delay override (`test_link_modes.gd`); `Bosses.readiness` returns `[]`, so chapter 7 cannot start |
| 9 | Blender scripts reproduce the reference from a clean checkout | partly (not verified) | paths fixed and README (#152); `bpy` not installed, render never run here |
| 10 | Demo mode about 3 minutes, no errors | done | CB-004 path: soak 199.7 s of game time, 0 errors (`test_demo_soak.gd`, limit 240 s) |

CB-003 cut order: Defence Grid, Frost Warden, cargo escort, Earth recipe variety, boss 2 dead zone, full final-boss phases (keep the scripted IN SYNC), section 8.

## CB-004: the chase finale (all parts merged)

Demo path: splash → launch → card → landing → hub → loadout → surface run → results → **chase → cliffhanger** → end card. The deep dig is off `--demo` only.

| Part | State | On main |
|---|---|---|
| Chase rules, scene, autoplay | done | #169, #186, #189; `test_chase_rules.gd`, `test_chase_mission.gd` (autoplay destroys the Echo on a live and a late feed) |
| Earth interceptor, fake copies | done | #171, #174; `test_interceptor.gd` |
| Pursuer, track, effects and sound | done | #170, #175, #181, #182, #183 |
| Chase lines, cliffhanger cutscene | done | #165, #177, #180 |
| Demo flow swap, soak limit | done | #187; `test_demo_chase.gd`, `test_demo_soak.gd` |

- Soak (`--demo --autoplay --soak`, headless, 60 fps fixed): 199.7 s total; chase 31.0 s, cliffhanger 13.8 s; Echo destroyed with 2 missiles, 0 rover hits.
- Normal play: the globe offers the chase from chapter 3 (5 km driven in total) until it is won; escaped or caught returns to the hub.
- A presenter who loses the chase in `--demo` still gets the cliffhanger, which shows the Echo's wreck. CB-004 does not cover this.

## Blockers

None. Open questions for Timothy: which voice take to re-record (waiting on his pick, reported by the lead); the licence for #160; status-light colours; the packet strip (dots or arrowheads); whether Run at 1.0 → 1.6 s is the right difficulty. Also: the dig radio shadow blocks commands only and an unprogrammed bot below it is lost after 6 s (#104); any surface run reveals a site's deposit and the authored story run is off the hub flow (#114); 3 consumable slots and battery 1 = 1 s (#106).

## Open items

Review #173 (issue still open). Fixed: 1 (#184), 2, 4, 5, 6 (#185), 3 (#179), 7 for the cutscenes that exist (#188). Not fixed:

- **7 (part):** `mirror_intro`, `the_jammer` and `the_silence` have no file.
- **8:** no route to later content: Echo shards come only from the encounter behind `echo_hurler`; nothing calls `open_dead_zone`; `Bosses.readiness` returns `[]`.
- **Latent, Echo:** a rover lost mid-attack still clears the encounter without emitting `ended` (`enemies/EchoHurler.gd`).
- **Latent, Echo on Polar Rim:** boulder warning against ice deferral, still unverified.
- **Latent, Mirror arena:** forces camera Mk III and does not restore the player's tier.

Others:

- #160 (rigged martian crowd model) is a draft until its licence is confirmed.
- Voice re-record awaits Timothy's pick.
- The soak shows a first-frame hitch of about 150 ms at the start of the chase step (148 ms on this check; other steps also hitch at 104–129 ms).
- `docs/DEMO_SCRIPT.md` still describes the old Mining demo, and `README.md` says the chase is not on `main`.
- `tests/run_tests.gd` calls `after()` without `await`, so an awaiting `after()` leaks state into later tests (`test_flow.gd` has one).

## Next tasks

1. A person plays the `--demo` path start to finish, chase included.
2. Rewrite `docs/DEMO_SCRIPT.md` and the README flow for the chase ending.
3. Warm up the chase scene to remove its first-frame hitch.
4. Run: fire fitted weapons through `Combat`; add `ice_tyres`; decide on `echo_hurler`.
5. Wire the dead zone on the globe to the Mirror arena; history-replay reveal; then the scripted IN SYNC.
6. Ask Timothy the [CONFIRM] items.

## Demo-path checklist (`--demo`, CB-002 as changed by CB-004)

Ticked items are covered by tests and the soak, not yet by a person.

- [x] Splash → New Game goes to the pad
- [x] Countdown, hold Space, fire and smoke, cut to orbit, TMI burn
- [x] Slow tutorial with at least one teach beat; status light cycles red → yellow → green
- [x] Dust-storm landing with the nose camera; soft, hard and crash outcomes
- [x] Hub (globe) → loadout with the Scrap Bot free and the unbanked warning
- [x] Surface run: scooping, one bank at an uplink pad, UNBANKED and BANKED counters
- [x] Results screen with the sieving breakdown
- [x] Chase: the Echo behind, missiles marked by lane, the scripted win
- [x] Cliffhanger cutscene with "TO BE CONTINUED", then the end card
- [x] Whole run about 3 min 20 s of game time, no errors in the log
- [ ] Played start to finish by a person
