# Last Signal

CamHack 2026 · theme: Out of Sync. You are mission control on Earth, driving a rover on Mars. **You see the past, you control the future.**

Godot 4.7.2, GDScript only.

## Run

```sh
tools/godot.sh --path .                       # full flow from the title
tools/godot.sh --path . -- --demo             # short demo mode (~2 min)
tools/godot.sh --path . -- --demo --autoplay  # the demo plays itself (attract mode)
tools/godot.sh --path . -- --mission=run      # start at a mission: launch | run | mining
tools/godot.sh --path . res://missions/run/Run.tscn   # one scene alone
tools/check.sh                                # import + tests + headless boot (what CI runs)
```

`tools/godot.sh` uses `$GODOT`, then `~/Applications/Godot-4.7.2.app`, then `godot` on the PATH, then `/Applications/Godot.app`.

## Controls

| Key | Action |
|---|---|
| W / S | speed up / slow down (run), move (launch) |
| A / D | lane left / right (run), move (launch) |
| Space | throttle (launch), jump (run), continue (cards) |
| E | use power-up |
| mouse | drag blocks in the Mining editor; click a palette block to append it |
| F1 | skip mission |
| F2 / F3 | delay −/+ 0.5 s |
| F4 | trigger blackout |
| F5 | toggle true-position ghost |
| F6 | force a stream glitch |
| F7 | spawn a falling rock |
| F8 | cycle the camera tier Mk I → IV |
| F9 | cycle the return delay ×1.0 / ×0.5 / ×0.0 |

**Without the Fn row (MacBook):** these work alongside the F keys, everywhere (title, globe, cards, missions) and never reach the Mining editor.

| Key | Action |
|---|---|
| ` (US) or § (UK), the key left of 1 | open / close the **dev panel** (mouse): delay slider, return delay, camera Mk I–IV, skip mission, trigger blackout, refill hull, force glitch, and a status line |
| − / = | lower / raise the **delay multiplier** by 0.1 (×0.0 to ×1.5; a notification shows the new one-way delay). It stays across missions until you change it; ×1.0 is the game as designed |
| Shift + Enter | skip the current mission or screen (same as F1) |

## Where things are

- `agent-build-prompt.md`: the product brief. `docs/change-briefs/`: approved changes on top of it (CB-001, CB-002).
- `docs/CONTRACTS.md`: the shared APIs (Link, HUD, FeedView, GameState, command and program formats).
- `docs/STATUS.md`: milestones, owners, blockers, demo checklist.
- `DECISIONS.md`: decisions and assumptions.
- `docs/design/`: look and HUD references.
- `AGENTS.md`: rules for the agents working on this repo.

## State

Tag `demo-v0.4`. Flow: title → intro → site globe → Launch → Run to the Mine → Mining (Deep Canyon, level 4c with the solar-conjunction blackout) → end card, with story cards between.

Change brief CB-001 is in: camera tiers Mk I–IV (F8 cycles them; Run upgrades to Mk II part-way), a low-sun lighting rig with a dirt-track road and canyon terrain, the panel-free HUD in Barlow, mining hazards with warnings, ABORT / RETREAT and sensor blocks, and the holographic site globe.

In `--demo` the whole run takes a little over 2 minutes. Mining starts at 4c with a blind program loaded; wrap its move in `if rock ahead` (three drags) and upload before the conjunction.

Left: a human playtest pass and balance; the objective block and loss-of-signal restyle; tier extras. Behind flags that are off: the Solkin encounter. Not built: upgrade shop, 2-player boss. See `docs/STATUS.md`.
