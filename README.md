# Last Signal

CamHack 2026 · theme: Out of Sync. You are mission control on Earth, driving a rover on Mars. **You see the past, you control the future.**

Godot 4.6.1, GDScript only.

## Run

```sh
tools/godot.sh --path .                       # full flow from the title
tools/godot.sh --path . -- --demo             # short demo mode (~2 min)
tools/godot.sh --path . -- --mission=run      # start at a mission: launch | run | mining
tools/godot.sh --path . res://missions/run/Run.tscn   # one scene alone
tools/check.sh                                # import + tests + headless boot (what CI runs)
```

`tools/godot.sh` uses `$GODOT`, then `godot` on the PATH, then `/Applications/Godot.app`.

## Controls

| Key | Action |
|---|---|
| W / S | speed up / slow down (run), move (launch) |
| A / D | lane left / right (run), move (launch) |
| Space | throttle (launch), jump (run), continue (cards) |
| E | use power-up |
| F1 | skip mission |
| F2 / F3 | delay −/+ 0.5 s |
| F4 | trigger blackout |
| F5 | toggle true-position ghost |
| F6 | force a stream glitch |
| F7 | spawn a falling rock |

## Where things are

- `agent-build-prompt.md`: the product brief.
- `docs/CONTRACTS.md`: the shared APIs (Link, HUD, FeedView, GameState, command and program formats).
- `docs/STATUS.md`: milestones, owners, blockers, demo checklist.
- `DECISIONS.md`: decisions and assumptions.
- `docs/design/`: look and HUD references.
- `AGENTS.md`: rules for the agents working on this repo.

## State

Skeleton with working contracts and stubs. Missions are placeholders (Space finishes each one). See `docs/STATUS.md`.
