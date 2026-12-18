# Target Cycle XIV 0.1.0

Left/right cycles **enemies only** while you are engaged or a monster has
completed a hostile action against you in the last N seconds. If no enemy is
eligible, left/right targets you. Direction is relative to your current target
(or you when you have none), and the enemy cycle wraps.

Up/down are **not intercepted**. The game's native target cycling (you, your
party, your alliance, trusts in the roster, with its own wrap and prompt rules)
runs unchanged.

## Permissions

- `input.capture` — take the left/right pad presses while the filter is active.
- `actions` — target/attack from the player's own pad input.

No `automation`, packets, config, profile or UI changes.

## Settings

- **Aggro window (seconds)**, default 8. How long one completed hostile action
  against you keeps the filter active.
- **Filter target prompts**, default off. Off keeps spell and ability target
  prompts native. On is experimental: a prompt can restrict which target kinds
  it accepts, so choose it only if you want the filter inside prompts.

## Command

`//tcx` prints whether the filter is active and how many recent hostile actors
are recorded.

## Limits

- Aggro starts at the first **completed** hostile action against you, not when a
  monster merely starts chasing you. An attacker outside the client's known
  range cannot open the window.
- Recent-action recipients do not prove the monster is still on you.
- Enemy classification is approximate: exact hostility, charm, Monstrosity,
  `/ignorepet` and `/ignoretrust` state are not all exposed by the Lua API.
- A mob pet whose owner is out of client range is treated as non-enemy and
  omitted.
- Screen order uses `game.camera()`. The native step can use the event/rig
  camera in special states; those states are already gated out here.
- The 50-yalm range matches the game's normal target range.
