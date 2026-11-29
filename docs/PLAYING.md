# Playing Last Signal

README-ready text (README.md is being edited in PR #318).

## The pitch

**Every order arrives late.** You are mission control on Earth, flying a ship and then driving a rover on Mars. The picture is live, but nothing you do takes effect until your order has crossed the gap. That is our answer to *Out of Sync*: you and your machine are never in the same moment, so you steer early, land early, call missiles onto where the enemy will be, and, underground where the signal dies, write the rover a program before it goes.

## Running it

Needs Godot 4.7.2. Run from the repo root.

```sh
tools/godot.sh --path .              # the full game
tools/godot.sh --path . -- --demo    # the 3-minute demo
```

A `--present` mode is planned and not on `main` yet.

**Save slots:** five. New Game asks for a slot and Load lists them; the game saves itself to the slot in play. `--demo` and autoplay runs never touch your saves.

**Dev panel:** the key left of 1 (`` ` `` on a US keyboard, `§` on a UK Mac). It changes the delay and camera, triggers a blackout or a glitch, refills the hull, skips a mission and adds resources (Tab to the list, ↑↓ to choose, Enter to add, Ctrl+Enter for all). Also: `-` and `=` scale the delay, Shift+Enter or F1 skips, Esc opens settings.

## Controls

| Where | Keys |
|---|---|
| Launch from Earth | Hold Space to go and to burn; let go in the green |
| Asteroid field | Hold W A S D to steer; watch the crosshair (yellow: on its way, green: there, red: rock ahead) |
| Mars approach | W / S raise or lower the low point; hold S to burn into orbit |
| Landing | W A S D lean, Space more thrust, Shift less, E cuts the engines |
| Surface run | A / D lane, W / S speed, Space jump, E power-up, F fire (once armed), B bank, R return |
| Chase | A / D lane, W / S speed, Space jump, 1 2 3 call a missile on a lane |
| Deep dig | W A S D drive, Space drill, E extract, R / F lift up or down, or build a block program and Upload |
| The Silence | A / D lane, Space jump, 1 2 3 missile or laser, J K L interceptor, E fires the lance |
| Hub and base | Mouse, or left / right and Space; Esc backs out |

The game teaches each one as you reach it, and the on-screen hint is the authority.

## The whole story in ten lines

1. Launch from Earth and burn for Mars while the delay grows.
2. Thread the asteroid field, then enter Mars orbit.
3. Land through a dust storm and set up a base.
4. Drive surface runs: scoop ore, bank it from uplink pads, get home.
5. Dig deep with a programmed rover and find lumenite.
6. Build: workshop, refinery, optics, comms and more, each built at once.
7. Meet the Solkin, then the Echo that has been watching the delay.
8. Beat the Echo with Earth's slow missiles and arm the rover.
9. Ship materials home; Earth sends better kit back.
10. Go into the Silence, take down the jammer, and for once be in sync.
