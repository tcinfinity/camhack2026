# Status — Last Signal

Updated: 2026-11-29, CB-003 audit (main `fd99572`, 700 tests, CB-002 demo path complete with the landing; CB-003 pieces exist but most are not yet reachable from the hub)

## Milestones

CB-002 (approved 2026-11-28) re-plans everything not yet started around a new demo path. `demo-v0.5` is the fallback build (old flow). Rows marked ★ are on the 3-minute demo path.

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

Tags: `demo-v0.1` … `demo-v0.5` (`5df8bf1`, old flow), `demo-v0.6` (`99067b7`, CB-002 flow without the landing), `demo-v0.7` (`a695cdc`, with the landing), `demo-v0.8` (`0292398`).

## CB-003 (adopted 2026-11-29; behind the CB-002 demo path)

Audited on `origin/main` `fd99572`. "Done" means by tests or captures, not yet by a person. Open PRs are in review and do not count as done.

| WS | What | Owner | State | On main | Missing |
|---|---|---|---|---|---|
| CB3-0 | Contracts, stubs, `FEED_DELAY`, delay modes | Lead (via A) | done | #133, #136, #144; `test_cb003_contracts.gd`, `test_link_modes.gd`, `test_feed_delay.gd` | |
| WS-1 | Base diorama and buildings | wave 1 | partly | #132, #137, #143, #152; `test_base_*.gd` | `base/Base.tscn` is not opened from the hub or Main; nothing on the loadout screen reads `requires` or unlocks; glTF export not used (built in Godot); #157 (in review) completes builds after runs |
| WS-2 | Combat and weapons | wave 1 | partly | #129, #140; `test_combat.gd`, `test_combat_demo.gd` | arena demo only: no weapons in the loadout or the run (the Echo encounter has a stand-in cannon) |
| WS-3 | Story and cutscenes | wave 1 | partly | #134, #139, #148, #150; `test_story.gd`, `test_cutscene.gd` | `NextGoal` shows only inside the unwired base screen; nothing plays a chapter's cutscene; only `first_solkin` and `first_echo` exist (no `mirror_intro`, `the_jammer`, `the_silence`); #154, #157 in review |
| WS-4 | Ice, Polar Rim, water | wave 1 | partly | #138, #145; `test_surfaces.gd`, `test_surfaces_markers.gd` | runner hook in review (#155); no `ice_tyres` module to fit; nothing in game calls `WaterPlant.run`; `unlocked_polar_rim_survey` is read by nothing |
| WS-5 | Echo minibosses | wave 2 | partly | #149, #153; `test_echo_hurler.gd`, `test_echo_encounter.gd` | behind flag `echo_hurler` (off); not tied to chapter 3 in the hub flow; cannon not through `Combat` |
| WS-6 | Earth logistics | wave 2 | partly | #146; `test_shipments.gd`, `test_shipments_panel.gd` | panel not opened from the hub; shipments advance only with #157 (in review); no history-replay reveal; cargo escort (optional) not started |
| WS-7 | Bosses and The Silence | last | not started on main | `Link.set_delay_override` (#136); chapters 5–7 data (#139); `Bosses` is a stub | Mirror rules in review (#156); arena, globe dead zone, The Silence not started |
| WS-8 | Graphics pipeline and GPU roadmap (section 8) | backlog | not started | Blender scripts only (`tools/blender/`) | no milestone blocks on it |

### Acceptance checks

| # | Check | State | Evidence and gap |
|---|---|---|---|
| 1 | Base matches image 11; Armoury build unlocks the cannon in the loadout | partly | `test_base_diorama.gd`, `test_base_card.gd`, `docs/captures/feat-base-diorama/`; base not on the hub, loadout has no cannon; likeness not judged by a person |
| 2 | Upgrade with a missing building shows the exact requirement | partly | `test_base_card.gd` `test_a_locked_upgrade_shows_the_exact_requirement`; only in the base screen's UPGRADES tab, loadout does not enforce it |
| 3 | Ice defers to the exit, fair exits, ice tyres, ice → water → propellant | partly | rules and economy pass in `test_surfaces.gd`; run hook in #155; no ice tyres module; no water plant control |
| 4 | Shipment returns missiles; first canister triggers the history replay | partly | `test_shipments.gd` (transit, missiles, doomed canister); history replay not built |
| 5 | Every weapon lands at d + f + t_flight with a correct marker | done | `test_combat.gd` `test_hit_lands_at_lead_time_with_live_and_delayed_feed`, `test_auto_turret_has_no_delay_at_all` (#129) |
| 6 | Boulder dodged by lane, trench or timed DIG; warnings ≥ d + f + 1.5 s | done (demo and flag only) | `test_echo_hurler.gd` (#149, #153); `HazardDirector` gives d + f + 2 |
| 7 | Dead zone on the globe, Houston line, The Mirror, cleared on defeat | not started on main | rules in #156; no globe overlay or arena |
| 8 | Final boss: readiness list, phase 3, `0.0s · IN SYNC` | not started | only the delay override (`test_link_modes.gd`); `Bosses.readiness` is a stub |
| 9 | Blender scripts reproduce the reference from a clean checkout | partly (not verified) | `tools/blender/` and its README (#152); nobody has recorded a clean-checkout render |
| 10 | Demo mode about 3 minutes, no errors | done | `test_demo_soak.gd` (limit 210 s; #149 and #153 report 194 s), `tools/check.sh` OK |

CB-003 cut order: Defence Grid, Frost Warden, cargo escort, Earth recipe variety, boss 2 dead zone, full final-boss phases (keep the scripted IN SYNC), section 8.

## Blockers

None. Open questions for Timothy: status-light colours (CB-002 asks to confirm at the first playtest); the packet strip (dots or arrowheads); whether Run at 1.0 → 1.6 s is the right difficulty. Also: the dig radio shadow blocks commands only and an unprogrammed bot below it is lost after 6 s (#104); any surface run reveals a site's deposit and the authored story run is off the hub flow (#114); 3 consumable slots and battery 1 = 1 s (#106).

## Next tasks

1. Merge the open PRs #154–#158 (#157 hub run hooks, #155 ice in the run, #156 Mirror rules, #154 and #158 audio and story lines).
2. Hub wiring: open the base screen (with NEXT) and the shipments panel from the globe; play chapter cutscenes on `chapter_started`.
3. Loadout: enforce `requires`, add the `ice_tyres`, trench shovel and rover cannon modules.
4. Run: fire through `Combat`, then decide whether to turn `echo_hurler` on.
5. Water plant control on the building card; history-replay reveal for the first canister.
6. WS-7: Mirror arena and globe dead zone, then the scripted ~30 s IN SYNC (pitch minimum).
7. A person plays the `--demo` path start to finish; ask Timothy the [CONFIRM] items.

## Demo-path checklist (`--demo`, CB-002, about 3 minutes)

- [x] Splash → New Game goes to the pad (by tests and the soak, not yet by a person)
- [x] Countdown, hold Space, fire and smoke, cut to orbit, TMI burn (by tests and the soak, not yet by a person)
- [x] Slow tutorial with at least one teach beat; status light cycles red → yellow → green (by tests and the soak, not yet by a person)
- [x] Dust-storm landing with the nose camera; soft, hard and crash outcomes (by tests and the soak, not yet by a person)
- [x] Hub (globe) → loadout with the Scrap Bot free and the unbanked warning (by tests and the soak, not yet by a person)
- [x] Surface run: scooping, one bank at an uplink pad, UNBANKED and BANKED counters (by tests and the soak, not yet by a person)
- [x] Results screen with the sieving breakdown (by tests and the soak, not yet by a person)
- [x] Deep dig: upload, blind stretch below 80 m, echo-probe reveal (by tests and the soak, not yet by a person)
- [x] Whole run about 3 minutes, no errors in the log (by the soak and `tools/check.sh`)
- [ ] Played start to finish by a person
