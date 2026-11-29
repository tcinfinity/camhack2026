# Agent rules — Last Signal

Read these first: `agent-build-prompt.md` (the product brief), `docs/change-briefs/CB-001.md`, `CB-002.md`, `CB-003.md`, `CB-004.md` and `CB-005.md` (approved changes; the newest wins where they conflict), `docs/CONTRACTS.md` (shared APIs), `docs/design/README.md` and the images beside it, `docs/STATUS.md`.

The lead agent plans, reviews and merges. Timothy is the human owner.

## Ownership

| Area | Owner |
|---|---|
| `autoload/`, `hud/`, `fx/`, audio, `Main.*`, `story/`, `scenes/` | Worker A |
| `missions/launch/`, `missions/run/`, `art/`, `levels/run_*` | Worker B |
| `missions/mining/`, `blocks/`, `levels/mining_*`, `levels/sites/`, `tests/test_interpreter.gd` | Worker C |
| `hud/` (status light, teach overlay, cargo counters), `scenes/Loadout.*`, `scenes/Results.*` | Worker D |
| `missions/launch/` cutscene and TMI, `missions/landing/` | Worker E (CB-002) |
| `missions/dig/`, `data/yields.json` | Worker C |
| `autoload/Economy.gd`, `Loadout.gd`, `SaveGame.gd`, `scenes/Splash.*`, hub flow, upgrades | Worker A |
| `autoload/RunState.gd`, endless runs, scooping, uplink pads, tutorial field pacing | Worker B |
| `project.godot`, `docs/CONTRACTS.md`, `missions/Mission.gd`, `tools/`, `.github/`, `tests/run_tests.gd`, `tests/TestCase.gd` | Lead |

Do not edit files outside your area. Exceptions that need no permission: your own section of `autoload/Tuning.gd`, appending your lines to `story/radio.json`, and your own test files. If you need anything else changed, or a contract changed, write the request in your PR or tell the lead; don't work around it.

## Running things

- Godot is 4.7.2. Always use `tools/godot.sh`.
- `tools/check.sh` runs what CI runs (import, tests, headless boot) and fails on any script error. Run it before every push.
- Screenshot: `tools/godot.sh --path . <scene.tscn> -- --capture=out/name.png --capture-after=3.0` (real renderer; a window opens briefly). Look at the PNG yourself and compare it with `docs/design/`. `out/` is git-ignored; copy the captures you want in a PR to `docs/captures/<branch-name>/`.
- Fix all errors and warnings before moving on. No debug prints left on.

## Git

- Never commit to `main`. Work on your branch in your own worktree; the lead merges PRs.
- Branch names: `<type>/<scope>-<short-desc>`, from the latest `main`.
- Conventional Commits: `type(scope): imperative summary` (≤ 72 chars). Types: feat, fix, refactor, test, docs, chore, perf, style, ci. Scopes: link, hud, fx, run, launch, mining, blocks, story, audio, ci.
- Small commits that each leave the project running. Push at least every 30–45 minutes and at every passing checkpoint.
- Open a **draft PR** after the first meaningful commit (`gh pr create --draft`). Mark it ready when the acceptance checks pass.
- PR title in Conventional Commit form. Body sections: What / Why / How tested / Screenshots / Contract changes / Follow-ups. Link the milestone and its acceptance checks. Aim for under ~400 changed lines; split bigger work into a series of PRs.
- When the lead says main moved: `git fetch && git rebase origin/main`, resolve conflicts on your branch, `git push --force-with-lease`. Never force-push `main`.
- After your PR merges, start the next branch from fresh `origin/main`.

## When you finish a task

Reply with a short summary: what changed, how it was tested, open issues. Stop and report rather than spend more than ~30 minutes stuck on one blocker.

## Priorities

A working 3-minute demo (Launch → Run → Mining with blackout, in `--demo` mode) beats feature count. If something is half-working, put it behind a `GameState.flags` entry that is off, and say so in the PR.

## Agent skills

### Issue tracker

Issues and specs are GitHub issues on `tcinfinity/camhack2026`, managed with `gh`. See `docs/agents/issue-tracker.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.

### Which skills

Use `tdd` for features and fixes, `diagnosing-bugs` for bugs and `pr` for PR bodies.
