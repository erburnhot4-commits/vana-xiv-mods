# Spell Groups (`xiv-spell-groups`)

Type a group command to open a pick-list; the pick is used on the target you typed, exactly as typed.

    //bar <me>    //bar <t>    //indi <p1>    //debuffs <bt>

Groups: tele summon roll rune bar barra barstatus gain boost carol etude mazurka ninbuff indi en trust spikes storm debuffs buffs custom1 custom2 custom3.
Only entries you have learned, at a level your main/sub job (at the synced level) can use, are listed. Rows you can
use but not right now (low MP, recast) are dimmed; confirming one still sends it and the game answers.

Keys: Up/Down (wraps), Enter/A confirm, Esc/B close, mouse click confirms. Typing the same command again closes it.
No target typed: self-only entries go on `<me>`, others open the target cursor (`<st>`); the *No Target Typed* setting
can leave it to the client instead.

Window: a normal client window, drag it by the title; the client remembers one place for all groups.

Ordering: **Fixed / Auto / Manual** in one row at the top; the line above shows the order in use (`Order: fixed`).
**Manual** starts a sorting session: Enter/A picks the row under the cursor up (it is marked `moving`), Up/Down carry
it through the list, Enter/A puts it down; **Done** ends the session. Casting is off while a session is open and comes
back when it ends. The order is saved per group and per job.

Prune: the **Prune** button under the order row. In prune mode Enter/A (or a click) turns the row under the cursor
**off** instead of using it; turned-off rows stay on screen greyed out with `off` in the right column, so you can turn
them back on. **Done** leaves prune mode, and turned-off entries are no longer listed. The state is kept per
character and per group, by entry name, so it applies whichever job opens the list.

`//buffs` is the counterpart of `//debuffs` (Protect/Shell, Regen/Refresh/Haste, Stoneskin/Aquaveil/Blink/Phalanx,
Reraise, Sneak/Invisible/Deodorize, and the common songs). With no target typed its entries go on `<me>`; a typed
target is used as typed.

Custom lists: `//custom1`, `//custom2` and `//custom3` each list **every skill the character can use right now** —
each learned spell the main/sub job can cast, then every ability the game offers (job abilities, weapon skills, pet
commands), A-Z with their MP or recast. They exist to be pruned: press **Prune** and turn off the entries you do not
want. Each custom list keeps its own pruned set (prune is per group), so the three can be filled differently.

Permission: `actions` (to cast / use abilities). Gamepad: put `//bar <t>` in a Hotbars or macro slot.
Add a group: add one table to `groups.lua`, plus a `[commands.<name>]` block in `mod.toml`.
