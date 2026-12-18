# temp/ — work in progress

`latest/` holds the approved set.

## WIP — `XIV Aggro List_1.2.11.zip` (self-actions never change a row; not approved)

Built into `temp/` on top of `latest/XIV Aggro List_1.2.9.zip` (that file is untouched). Manifest
`1.2.11` — bare, so on approval it just moves to `latest/` (1.2.9 goes to `archive/`), nothing to strip.
`XIV Aggro List_1.2.10.zip` (the first attempt, below) is in `archive/`.

**Report 2 (2026-12-08):** "if an enemy casts a buff on itself *in combat*, it disappears from the Aggro
bar for a second."

Cause: the 1.2.10 guard only recognised a self-action **when the actor's own target entry carried
results** — `on_self` was set inside the `#t.results > 0` test. When the client reports a self-cast with
no result on the caster (an empty `results`, a missing `results`, or no target entry at all), `on_self`
stayed false, the action fell through to `self.seen[actor] = nil`, and the row was **cleared**. In combat
that took the monster off the bar until its next real hit — its next melee round, a second or two later.
Out of combat the same path is invisible (there was no row to clear), which is why report 1 looked fixed.

Fix (1.2.11): **only an action that lands on someone other than the actor changes a row.** Recipients
are the targets whose id is not the actor and that carry results; when that list is empty the action
returns without touching `self.seen` at all — so a self-buff (in any shape the client sends it), a
self-heal and a completed action that landed on nobody all leave the row exactly as it was. Rows now
leave only through `rows()`: the 8 s window, defeated/untargetable, hp 0, or out of range. An AoE that
catches the monster *and* someone else still counts, and the monster is still not listed among its own
recipients.

**Report 1 (superseded by 1.2.11).** "when non-aggroed mob casts a skill buff on itself, that shows on
aggro bar, even when he's not gonna attack me. It shouldn't be happening." The 1.2.10 build stopped a
self-directed action from *adding* a row (the acting monster was no longer counted as its own recipient,
and an all-self action was ignored) — but, as report 2 shows, it missed the shapes where the client
sends no result for the caster.

- Files: `src/observer.lua` **and** the bundled `_m18_00.lua` chunk (the client runs the chunk; kept
  in sync — verified identical), plus `mod.toml` version `1.2.11`. Same 20-entry file set as 1.2.9;
  `img/`, `init.lua` and the chunk `_m18_01.lua` untouched.
- Check: `/tmp/opencode/aggro-observer-test.lua` (loads `src/observer.lua` alone; no client needed),
  **22 cases**. **Against 1.2.9: 14 fail. Against the 1.2.10 build: 5 fail. Against 1.2.11: 22/22
  pass**, run against the built zip's own `src/observer.lua`. New in this round: a real hit followed by
  a self-buff with an empty `results`, with no `results` field, and with an empty target list all keep
  the row and its age; buffing itself repeatedly between real hits keeps one unchanged row and the next
  real hit refreshes it; a self-buff alone still shows nothing. Plus the earlier cases: self-buff spell /
  self-buff mob skill / self-heal all ignored; attack on you = red; attack on an outsider = yellow; a
  real hit followed by a self-buff keeps the row and its 8 s expiry; AoE (monster + you) = red with the
  monster not a recipient; casting-start (categories 7/8) still ignored.
- `luac5.4 -p` clean on every Lua file; `zipfile` test ok; chunk `src.observer` == loose source.
- **Not in-client verified.** Still open by design: a monster buffing *another* monster still shows
  (yellow) — that recipient is not the actor. Say the word if that should be ignored too. Also by design
  now: a completed action that lands on nobody no longer clears a row, so a monster's row can linger up
  to the full 8 s after its last real hit.

## WIP — `Pad Mode Expanded 2.0_2.0.1+icons.4.shadow.3.zip` (skill-name glow; not approved)

`latest/Pad Mode Expanded 2.0_2.0.1.zip` is untouched (443-entry map, 277 PNGs).

**2026-12-07, newest build: `2.0.1+icons.4.shadow.3`** (the earlier glow builds, `…shadow.1` and
`…shadow.2`, are in `archive/`). Built on the `2.0.1+icons.4` export from `Download/` (2026-12-06 22:29, sha256
`fcf48daf…` — the file copied in here earlier today); that export now sits in `archive/Pad Mode Expanded
2.0_2.0.1+icons.4.zip` (a copy remains in `Download/`), and the `2.0.1+icons.2` build made here is in
`archive/Pad Mode Expanded 2.0_2.0.1+icons.2.zip`. The temp file carries its build label because
FOLDERS.md wants the filename version to equal the manifest.

### Skill Name Shadow (new)

Requested: the names shown under the slots while a bar is held should sit on a shadow for readability in
combat; three settings (blue shadow / black shadow / off); and the look is *not* a text shadow but a
separate glowing background element — a wide, horizontally stretched, semi-transparent electric-blue pill
with rounded ends, a bright centre fading to darker ends, heavily feathered (Gaussian-style) edges and a
soft outer aura, no border.

Look (the reference description, kept for reuse): *White text over a horizontally stretched,
semi-transparent electric-blue gradient bar. The bar has rounded ends, a bright blue centre, darker
navy-blue edges, and heavily feathered Gaussian-blurred boundaries. A subtle neon-blue outer glow
creates a soft illuminated effect. No visible border or hard edges.* The black version is the same
shape and treatment in black. The user's follow-up fix (2026-12-07) made the intended reading explicit:
a **soft elliptical capsule**, a smooth radial/elliptical alpha gradient (48% centre → 0% perimeter), no
rectangular shape, no solid or uniform fill, and never clipped — diffuse light behind the text, not a
coloured pill.

**shadow.3 — black shadow darker (user-reported: "blue shadow fine, black shadow needs to be darker,
decrease opacity i guess").** The black art was mid-grey `(62,64,74)` at the same 48% peak as the blue, so
over a dark background it *lifted* the scenery — a grey veil, not a shadow. It is now pure black at a lower
peak, 38%. Measured at the centre, flattened over a background:

| background | old black | new black |
|---|---|---|
| 235 | 151 | 147 |
| 200 | 133 | 125 |
| 150 | 107 | 94 |
| 110 | 86 | 69 |
| 70 | 65 | 44 |
| 40 | 50 (10 *lighter* than the scenery) | 25 |

So it is darker than before at every level, and it now darkens instead of lightening the darker ones.
Bands: 38/29/14/2/0% at r 0/0.30/0.55/0.80/≈0.95. Only the one PNG changed — the blue art is
byte-identical to the approved one, and no Lua changed (the opacity is baked into the PNG; the idle pair's
dimming still applies on top).

**shadow.2 — shape, opacity and clipping fix (user-reported).** The `shadow.1` art was a blurred *rounded
rectangle*: flat top and bottom edges, a core at 80% alpha, and an aura still at ~20% where the picture
ended, so the image's edge read as a cut — it looked like a coloured, opaque pill. Replaced by:

- **Shape:** one horizontally elongated ellipse. Alpha follows `A·(1−r²)^2.6` on the normalised
  elliptical radius `r = √((dx/a)²+(dy/b)²)` with compact support (0 from r ≥ 1), so every direction
  fades on its own and the shape has no corner, flat edge or boundary.
- **Opacity bands, measured on the shipped PNGs:** 48% at the centre, 37% at r 0.30, 19% at r 0.55, 3% at
  r 0.80, 0% from r ≈ 0.95. Largest alpha step between neighbouring pixels: **3/255**. The ellipse is
  isotropic in r (the major and minor axes give the same alpha at the same r — verified).
- **No clipping of the asset:** the canvas is 1000×200 and the visible ellipse spans only **70%** of it
  (`SHADOW_FILL`), leaving a fully transparent margin all round. **Alpha is 0 on all four border rows and
  columns**, so the picture's edge is padding, never a crop, and the fade cannot be truncated by the
  image. `init.lua` divides the drawn box by `SHADOW_FILL`, so the *visible* glow is still 2.4× the
  name's width and 1.9× its line height.
- **No clipping by containers:** in the preview page the `overflow:hidden` on the stage (which cut glows
  at the frame) is gone — only the background layer keeps its rounded clip — and the bars' horizontal
  scroller (which also clipped vertically, because `overflow-x:auto` forces the other axis) was removed.
  A glow near an edge now fades through it.
- **Unchanged:** colours, text styling, font, positions, layout and every other element.

- **Setting:** `mod.toml` → `name_shadow` (enum, default `blue`; options Blue shadow / Black shadow /
  Off). Read per redraw and part of the bars' redraw signature, so changing it re-lays the bars. The
  names keep their thin dark outline in every mode.
- **Art:** two baked PNGs, `img/ui/name_glow_blue.png` and `img/ui/name_glow_black.png` (**1000×200**,
  generated by `/tmp/opencode/make-name-glow.py`). Blue: centre `(120,215,255)` fading to `(8,36,96)` at
  the ellipse's ends, peak alpha **48%**. Black: **pure black `(0,0,0)` at every radius, peak alpha 38%**.
  Zero alpha at every border pixel; visible ellipse 70% of the canvas. These two are the only PNGs in the
  mod that `icon_map` does not name (UI art, not action icons).
- **Drawing:** one image per named slot at layer 3 (the name text is layer 4), **centred on the drawn
  text both ways**; the *visible* glow is `2.4 ×` the text's measured width and `1.9 ×` its line height
  (minimum `3.6 ×` the line height for very short names), and the drawn box is that divided by
  `SHADOW_FILL` so the padding lands at the box's edge. Alpha 110 instead of 255 on the bar of a pair
  that is not the held one. The width is first estimated from the character count, then **fitted to the
  drawn text's real width with `hud.bounds` on the next frame** — once per rebuild, up to 8 reads, no
  per-frame polling. A client without `hud.bounds` keeps the estimate instead of erroring.
- **Layout:** the band reserved under the bars uses the *padded* glow height, so nothing is cut off at
  the screen's bottom edge (checked at 1920×1080, slot 46, Screen Bottom, offset 0). The bars sit
  centred with wide screen margins, so the horizontal extent has room too.

`2.0.1+icons.4` continues the `icons.2` work described below; its own `CHANGES.txt` records the two
builds between: **icons.3** re-cropped all 1,444 art PNGs square with transparent rounded corners
(radius 16% of the side), and **icons.4** changed 24 matched skill pictures from the v5 match review
(Retrace, Sneak, Sepulcher, Scavenge, Bounty Shot, Drain Samba II, Last Resort, Avenger's Roll, Dragon
Breaker, Grand Pas, Flee, …) and added `ja|xiv 003111`. Those two came from another session; only their
integrity was re-checked here (below).

Defect found in my own `icons.2` build (now archived): it wrote 31 stray directory entries at the zip
**root** (`img/`, `img/actions/`, …) instead of under `pad-bars/`. The `icons.4` export has no such
entries.

Sources: `Download/xi-xiv-skill-match-v5.zip` — `out/xi_xiv_skill_matches_v3.tsv` (the reviewed table)
plus its `source-data/` (player actions, Lost/Occult, legacy) for the rest of the action icons.

- `src/icon_map.lua`: **2,659 entries** — the 1,296 matched skills, the 32 keys kept from the old map the
  match does not cover (the mod's own `input|`/`choice|`/`ws|` and the 19 pet/generic commands it
  excludes), and **1,352 new "art only" entries** (1,116 `ja|`, 125 `ma|`, 111 `ws|`) for every other XIV
  action the package's sources name (`ja|xiv 003111` is the icons.4 addition, keeping the AST icon the
  24 re-pointed skills left behind pickable). Those keys have no XI action of that name in the player's
  list, so the picker lists them under **Art only** (its Type/Category/Show dropdowns filter them;
  "Has XIV art" / "XI only" still work).
  Of the 1,296 skills, 317 changed art file, 94 kept theirs, 885 gained one.
- **Action art: 1,444 files, every one named by the map.** All **999** XivUI pack files (the full
  `reference-art/components/hotbar/icons/custom/` set, so nothing is left in the package) plus **445
  native XIV icons** at `img/actions/native/<icon id>.png`, downloaded from XIVAPI
  (`https://beta.xivapi.com/api/1/asset/<tex path>?format=png`, 40×40 PNG). **A User-Agent header is
  required** — without one the endpoint answers `403 Forbidden`.
  1,344 natives were fetched in total (every icon path the package's sources name); 445 are the ones the
  map uses, the rest duplicate an icon the pack already carries by name.
- Leftover pack art with no action name (39 files: `classes/*` role glyphs, six `ast/0031xx` numeric
  names, the three `summons/*_GUI`, a few duplicates) got its own entry so it is pickable too —
  `ja|xiv <file name>` (e.g. `ja|xiv cascade`, `ja|xiv class tnk`).
- `mod.toml` version `2.0.1+icons.4`; `CHANGES.txt` carries the icons.2 → icons.4 history.
- **Checks (re-run on this build's zip):** `luac5.4 -p` clean on every Lua file; the map loads
  (**2,659 keys**) and **every path it names exists (0 missing of 1,444 action PNGs)**; the only PNGs the
  map does not name are the hard-coded `img/actions/mount.png` and the two `img/ui/name_glow_*.png`; every
  key is well formed (`<kind>|<lower case name>`); spot checks resolve (`ma|haste`, `ws|fast blade`,
  `ma|occult cure ii`, `ja|lost incense`, `ja|xiv cascade`, `ja|xiv 003111`); the stub suites pass
  (**names**, **Mods category**, **waits**, **mounts 11/11**) plus the **shadow** suite (blue/black/off,
  layer under the text, dimmed on the idle pair, fitted from `hud.bounds` once, glow stays on screen,
  estimated width when `hud.bounds` is missing, drawn box carries the padding, glow reaches past the text
  both ways); `zipfile` test ok. The shadow test was mutation-checked (a wrong `SHADOW_FILL` fails it).
- **Glow art checks (measured on the shipped PNGs):** alpha 0 on all four borders (both variants); peak
  48% blue / 38% black; bands blue 47/37/18/3/0% and black 37/29/14/2/0% at r 0/0.30/0.55/0.80/≈0.95;
  major-axis and minor-axis profiles agree at equal r (elliptical); largest neighbouring-pixel alpha step
  3/255; visible extent 18–82% of the canvas in both directions; black is `(0,0,0)` everywhere.
- Art 1,444 action PNGs **+ 2 glow PNGs**; zip **10.06 MB** (icons.4 was 10.06 MB). Approved 2.0.1 is
  2.25 MB.
- **Limits:** not in-client verified. The match table is the package's reviewed result (0 unmatched, no D
  tier); its own README still lists gaps (bar-status resistances, Protectra/Shellra ladders, some BLU
  physical moves have no better unused art in its 1,172-icon pool). The 39 leftover art entries carry a
  technical label ("Xiv …") because the sources give them no action name.

## 2026-12-06 — promotion pass (everything but the pad mod)

`XIV Buff Bar_0.1.9`, `XIV Enemy Info_1.0.8`, `XIV Party List_1.2.19`, `XIV Target Bar_1.2.16` and
`Spell Groups_0.4.3` (the `xiv-spell-groups.zip` WIP, renamed to the folder convention) moved from
`temp/` to `latest/`; the versions they replaced (`0.1.8`, `1.0.5`, `1.2.18`, `1.2.15`) went to
`archive/`. The pad mod was **not** promoted — both its builds went to `archive/`
(`…+art-sets.1.focus.2.mounts.1.zip` and `…+…modcmds.3.names.1.zip`) — and the `picker.6` build found
in `Download/` became `latest/Pad Mode Expanded 2.0_2.0.1.zip` (manifest `version = "2.0.1"`).

Every mod in `latest/` now carries a bare `major.minor.patch` in its manifest as well as its filename.
The five whose labels were stripped were also **bumped one patch** so the same number never names two
different zips (the label-carrying zips of Timers and Focus and Last Target were already in `archive/`;
Hotbars, Notify and Parser had none, and their new zips are byte-identical apart from that line):

| was | now |
|---|---|
| `Timers_2.0.6.zip` (`2.0.6+perf.1.sections.1`) | `Timers_2.0.7.zip` |
| `XIV Focus and Last Target_1.2.7.zip` (`1.2.7+perf.2.focus.2`) | `XIV Focus and Last Target_1.2.8.zip` |
| `XIV Hotbars_1.0.4.zip` (`1.0.4+smooth.1`) | `XIV Hotbars_1.0.5.zip` |
| `XIV Notify_1.2.7.zip` (`1.2.7+perf.1`) | `XIV Notify_1.2.8.zip` |
| `XIV Observed DPS - HPS Parser_1.1.9.zip` (`1.1.9+perf.1`) | `XIV Observed DPS - HPS Parser_1.1.10.zip` |

`Target Cycle XIV_0.1.0.zip` was renamed to `XIV Target Cycle_0.1.0.zip` to match the trailing-`XIV`
rule (its manifest version was already clean). All 24 zips in `latest/` were re-checked: file name
matches the manifest, no `+`, every zip opens and tests clean. The WIP sections below describe those
builds as they were before this pass.

## WIP — `xiv-spell-groups.zip` (Spell Groups 0.4.3; not approved)

Built into `temp/` (this mod is not in `latest/`). Against the copy in `Download/`: **1 file added**
(`prune.lua`), 4 changed, none removed.

- **`//buffs`** — the counterpart of `//debuffs`: a Buffs group (69 entries: Protect/Shell I–V and the -ra
  spells, Regen/Refresh/Haste, Stoneskin/Aquaveil/Blink/Phalanx, Reraise I–III, Sneak/Invisible/Deodorize,
  and the usual songs). Only spells the character knows, at a usable level, are listed. With no target
  typed its entries go on **`<me>`** (debuffs still use `<st>`); a typed target is used as typed. Added to
  `groups.lua` and `mod.toml` (`[commands.buffs]`).
- **Prune** — a new button under the sort modes (`prune.lua`, wired in `window.lua`). Pressing it puts the
  window in prune mode (`Buffs (pruning)`): Enter/A or a click **turns the row under the cursor off**
  instead of using it. Turned-off rows stay listed, greyed out, with `off` in the right column, so they can
  be turned back on; **Done** leaves prune mode and they are no longer listed. Sorting and the manual-order
  buttons are hidden while pruning. State: `storage.character.sg.off[group][name]`, per character and per
  group, saved on every toggle; heading rows are never toggled.
- **`//custom1`, `//custom2`, `//custom3`** — three groups holding **every skill the character can use
  right now**: each learned spell the main/sub job can cast, then every ability the game offers (job
  abilities, weapon skills, pet commands; traits and sub-list rows skipped), A–Z with MP or recast.
  `filter.build` gained `dynamic = { all = true }` for them. They exist to be pruned; prune is kept per
  group (`sg.off["custom1"]`, `sg.off["custom2"]`, `sg.off["custom3"]`), so the three lists are
  independent.
- **Manual sorting is now a session, like Prune** (all groups, not just the customs). **Fixed / Auto /
  Manual** are one row of plain buttons, and the line above shows the order in use (`Order: fixed`);
  **Prune** sits under them. Plain buttons, not a marked options row: a marked row sends nothing when
  the option already chosen is pressed again, and Manual has to be able to start a session every time. Pressing
  Manual switches to the manual order and opens a sorting session: Enter/A picks the row under the cursor
  up (marked `moving` in gold), Up/Down carry it through the list, Enter/A puts it down, and **Done**
  ends the session. Casting is off only inside a session and comes back when it ends; the old
  Move Up / Move Down / Cast row is gone. The client sends no event for arrow presses, so the window
  reads the list cursor every 0.05 s while a row is carried and moves it there (the order is saved on
  every move). The title shows `(manual)` while the manual order is in use, `(sorting)` / `(moving)`
  during a session and `(pruning)` in prune.
- **Fixed: "error converting lua boolean to i64".** The Fixed/Auto row passed `marked = false` while
  the manual order was in use. `ui.window` reads `marked` as a number when the window is made
  (`Elem` creation), and only `ui.update` accepts `false`; the field is now left out instead.
- **The cursor starts on the first skill (0.4.3).** The list element now comes **before** the button
  rows, so the window's cursor lands on row 1 instead of the Fixed button; the client keeps the cursor
  on its element **by id** across `ui.window` redraws, so it stays on the list afterwards. Layout is
  now: the target/order line, the list, then `Fixed / Auto / Manual` and `Prune` (or `Done`).
- `window.lua` also ignores an event that arrives after a cast closed the window.
- **Checks:** `luac5.4 -p` clean on every Lua file, before and after zipping; `/tmp/opencode/sg-prune-test.lua`
  **PASS** (buffs group shape and entries, every group has its `[commands.X]`, toggle/mark/shown, per group,
  saved); `/tmp/opencode/sg-window-test.lua` **PASS** (Prune button, prune mode on/off, greyed rows, hidden
  outside prune, still off on reopen, headings safe, a normal select still casts); it now also covers the
  sorting session (pick up, arrows carry, put down, Done, casting only outside a session, no move buttons,
  the saved order shown after Done, `marked` never a boolean and left out in manual); `/tmp/opencode/sg-filter-test.lua`
  **PASS** (`dynamic {all}`: spells + job abilities + weapon skills listed, over-level spells, traits and
  sub-list rows left out, duplicates merged, A–Z, MP/recast notes, self-only marked).
- **Limits:** not in-client verified. The buffs list is a curated set; a name the client does not know is
  silently not listed, so a missing song/buff is one entry to add in `groups.lua`.

## WIP — `Pad Mode Expanded 2.0_2.0.0.zip` (Mods category, waits, movable window, slot names; not approved)

Changes the macro builder of `latest/Pad Mode Expanded 2.0_2.0.0.zip` (that file is untouched; this is
the replacement candidate). Five files differ from `latest/`, no files added or removed.

- `src/builder.lua` — the Command type now sets a category: game commands are **Commands**, mod
  commands are **Mods**. A `MOD_COMMANDS` table lists the kit's own mods' commands (command, mod
  folder id, mod name, help text) — including **Spell Groups** (`//bar`, `//barra`, `//barstatus`,
  `//boost`, `//carol`, `//debuffs`, `//en`, `//etude`, `//gain`, `//indi`, `//mazurka`, `//ninbuff`,
  `//roll`, `//rune`, `//spikes`, `//storm`, `//summon`, `//tele`, `//trust`), so they can be built
  before that mod is installed. `live_commands()` adds every other **running** mod's commands from
  `mods.installed()` (id, name, `loaded`, `commands`), cached for 5 s and reset when the builder
  opens (`//pbe`, `//stow`, `//pops`, `//znm`, … appear while those mods are loaded). One row per
  command; the kit's help text wins over the mod name. `command_by_line` knows mod commands, so they
  offer no target prompt; `M.command` builds them exactly as typed (`//bar`, `//xtb details`).
- `init.lua` — `builder.reset_mods()` when the editor opens, so a mod loaded/unloaded since the last
  open is picked up.
- `init.lua` — the builder's waits are a second button row, **1s / 2s / 3s / CT** (the old fixed
  "Wait 1s"/"Wait 2s" pair became the first three; the action buttons are now Add action / Use for
  slot / Back). CT appends **`/wait cast`**.
- `src/builder.lua` columns — the command column now has a **fixed width (118)**, the target column
  44, and "What it does" takes what is left. Before, the name column had no width and the fixed
  200-wide description could squeeze it, so a command showed as a couple of letters.
- `src/runner.lua` — **`/wait cast`**: waits for the cast of the action just added to start (up to 1 s
  of grace while the line above is still being sent) and then for it to end, polling `game.cast()`
  every 0.1 s, capped at 30 s. An instant action is not held up for more than about a second. The
  numeric `/wait N` and `<wait N>` forms are unchanged.
- `init.lua` — the **Build a slot macro** window is no longer `modal`, so it can be dragged where you
  want it (modern UI: the client saves the place). It still takes the keys when it opens; the only
  losses are that it no longer opens centred and another mod window can take its keys.
- **Slot names while a bar is held** — every slot that shows an icon (FFXIV art or a native XI icon)
  now draws the action's name under it, at `size * 0.78`, dimmed with its bar when that bar is not the
  held one. `held_mask` gives the held bar, so names appear **only** while one is held: at rest the
  L1/R1 pair is drawn with no names, holding L1 (or R1) shows both bars **with** names, L1+R1 / L2+R2
  show their own bar's, L2 (or R2) the trigger pair's, and `mixed` (a shoulder and a trigger at once,
  not one of the bars) shows none. Slots whose picture is their label keep that label only.
  `macro_name` was split out of `label_of` so the under-icon name may run to 12 characters.
- `mod.toml` version `2.0.0+art-sets.1.focus.2.mounts.1.modcmds.3.names.1`; `CHANGES.txt` notes the changes.
- **Checks:** `luac5.4 -p` clean on every Lua file of the mod, before and after zipping; stub suite
  `/tmp/opencode/pmx-modcmds-test.lua` **PASS** (Commands/Mods categories, 40 kit mod commands with
  help, `//stow` added from a stub running mod, an unloaded mod contributes nothing, one row per
  command, no target prompt, `//bar` / `//xtb details` build as typed, `/attack <t>` unchanged, search
  finds mod commands, the fixed column widths, the list cached and `reset_mods` picking up a new mod);
  `/tmp/opencode/pmx-runner-test.lua` **PASS** (`/wait 1/2/3`, `/wait cast` polling from start to end,
  its 1 s grace and 30 s cap, the `<wait N>` suffix, plain lines); the mounts suite **11/11 PASS**;
  `/tmp/opencode/pmx-names-test.lua` **PASS** (real `init.lua` + `src/*` with stubbed hud/input/settings/
  storage/fs: no names at rest, both bars named while one of the pair is held, the chord bar alone for
  L1+R1, the trigger pair for L2, none for `mixed`, none again on release, and a label-only slot
  untouched).
- **Limits:** not in-client verified. `mods.installed()` is read only when the builder opens (plus a
  5 s cache), so a mod loaded after the editor is already open shows up on the next open, not live.
  Help text for non-kit mods is not exposed by the API, so those rows show the mod's name instead.

## WIP — status icons: `XIV Buff Bar_0.1.9.zip`, `XIV Party List_1.2.19.zip`, `XIV Target Bar_1.2.16.zip` (not approved)

Audit of the four mods that ship status art — Buff Bar / Party List / Target Bar (id → icon maps) and
Status Art (retail **sprite** → icon) — against `ff11/status-leftovers.md`. Approved items A–C applied;
D (Status Art), F (Barvirus) and G (Baramnesia) deliberately untouched.

- **A. Bar-silence (XI 110)** — `215567` → **`214833`** (XIV #1353 Silence Resistance) in all three
  mods, with `img/status/214833.png` added (from `status-icons/xiv/1353.png`).
- **B. Negate Terror (XI 294)** — was unmapped (so the retail icon drew); now **`229047`**
  (XIV #4959) in all three + its art. Negate Petrify `215608` and Negate Poison `215648` already matched.
- **C. Threnody (XI 217)** — Target Bar only (the only one of the three that draws enemy debuffs).
  One XI status covers every element, so `src/status_png.lua` resolves the element from the **spell
  that applied it** (`res.spell(param).name` → Fire / Ice / Wind / Earth / Ltng. / Lightning / Water /
  Light / Dark) and uses the **standard (non-II)** resistance-down art
  `621 · 1702 · 685 · 5025 · 576 · 431 · 3135 · 3136` (+ those 8 PNGs). Threnody and Threnody II both
  use it; an unknown source keeps the old generic `215431`. `src/combat.lua` records the applying
  action's param per (target, status) and carries it on the row; `src/xiv.lua` passes it to `lookup`.
- **Not changed:** Status Art — its map is per retail sprite, so the bar-spells (sprite `s57`) still
  draw `212551` "Defiance" there; Barvirus keeps `210515` "Antibody"; Baramnesia keeps the retail icon.
- **Checks:** `luac5.4 -p` clean on every Lua file of the three mods; stub suite
  `/tmp/opencode/tb-threnody-test.lua` **PASS** (all 8 elements and the two II spell ids checked → the
  standard art, an unknown spell → `215431`, Bar-silence → `214833`, Negate Terror → `229047`, all art
  present); every icon each map references exists (407/407, 407/407, 463/463, 0 missing).
- **Limits:** not in-client verified. Threnody only gets its element when the mod saw the cast; a
  status that arrives tracked (Timers) with no seen action falls back to the generic `215431`.

## WIP — `XIV Enemy Info_1.0.8.zip` (two XIV icon rows; not approved)

Replaces the single weakness row (and the window's weakness/resist lists) with **two icon rows**
under the target hp bar, using **XIV art** for every icon:

```
row 1  elements:  [weak…] [resist…]
row 2  statuses:  [weak…] [resist/immune…]
```

- `init.lua` — the row builder now builds two lists and draws them at `ei_w1_N` / `ei_w2_N`,
  right-aligned and ending left of the distance text as before, same icon size, **gap 2 → 1 px**,
  row 2 directly under row 1 (same 1 px). Within a row the **weaknesses come first**; the elements'
  weaknesses are sorted **strongest first** (150 % → 105 %), everything else keeps the data order.
  Tooltips now carry the value (`weak 150%`, `resist 85%`, `immune`).
- **Icons** — `img/xiv/<status id>.png`, copied from `status-icons/xiv/` and keyed by the ids in
  `ff11/status-leftovers.md` (down = weakness, up = resistance): elements Fire 1137/520, Ice
  2465/525, Wind 1052/522, Earth 1053/524, Lightning 1026/523, Water 1025/521, Light 4164/1712
  (Astral Cloak), Dark 3323/1713 (Umbral Cloak); statuses Slow 9/1352, Gravity 14/1350 (Heavy),
  Bind 13/1351, Blind 15/4960, Silence 7/1353, Sleep 3/4957, Stun 2/1349, Poison 18/640,
  Paralyze 17/4958, Petrify 1/450, Terror 66/4959. **38 new icons**; the 8 old `img/elements/*.png`
  are removed.
- **Icon fix (1.0.8):** the art is 24×32 (3:4) and was being drawn into a **square** box, so every
  icon was stretched sideways, and each one was **tinted** (green weak / blue resist / teal / dim) by
  `weak_colour`. The box is now `w = side`, `h = round(side * 4/3)` — the same shape the target bar
  gives its status slot (it reads this mod's `icon_units`) — the rows are spaced by that height, and
  the icons are drawn in their own colours (`ICON_INK` white tint). Widths, the 1 px gap and the
  shrink-to-fit are unchanged.
- The bag's **window** keeps the drops and one `Immune: …` line (statuses only, incl. **Requiem**,
  which has no icon). It no longer prints the Physical/Elemental/Debuffs weak/resist lines, and has
  **no placeholder**: when nothing is left the panel is hidden (the bag stays, for the drops).
- **Elegy is gone entirely** (`STATUS_HIDDEN`); physical entries still get no icons.
- `mod.toml` — version `1.0.7`, description and the two setting helps updated.
- **Checks:** `luac5.4 -p` clean on all six Lua files. Stub suite `/tmp/opencode/ei-rows-test.lua`
  (real `init.lua` + `src/*`, stubbed hud/game/fs/json/timer) **PASS**: rows are exactly
  `1137,2465,4164,521,522,1713,523` and `3,1351,640,1353,1350` for a fixture mixing weak/resist/
  immune/neutral, 1 px gaps, row 2 under row 1, tooltips `weak 150%` / `resist 85%` / `immune`,
  window text `Immune: Gravity, Poison, Requiem, Silence` + drops and none of the removed labels,
  and the no-immunity case leaves the panel hidden. Data sweep over all 239 zone files: no unknown
  status/element names, **max 8 element + 9 status icons** per mob.
- **Limits:** not in-client verified; icons are stretched to a square box (the XIV art is 24×32).

## WIP — `Pad Mode Expanded 2.0_2.0.0.zip` (mounts; not approved)

Adds **mounts** to the macro builder of `latest/Pad Mode Expanded 2.0_2.0.0.zip` (that file is
untouched; this is the replacement candidate). Only **one file is added** vs `latest/`:
`pad-bars/img/actions/mount.png`.

- `src/builder.lua` — a **Mount** type (`M.TYPES`); `all_of("mount")` lists the mounts we hold (the
  key items `3072 + index` → `res.mount(index)` names, sorted, category "Mounts"); `mount = "/mount"`
  in its command map so a slot builds **`/mount "Name"`**; mounts get no target prompt.
- `src/art.lua` — a `mount` alias + one clause in `mapped()` so **every** `/mount …` slot shows
  `img/actions/mount.png` (the game's own mount icon), while the `icon_map` path is unchanged.
- `img/actions/mount.png` — the client's mount-menu glyph (`mount   mnt_chco`, file id 39560),
  16x16 DXT3 extracted with the client's alpha doubling, upscaled to 40x40 to match the other
  action icons.
- `mod.toml` version `2.0.0+art-sets.1.focus.2.mounts.1`; `CHANGES.txt` notes both changes.
- **Checks:** `luac5.4 -p` clean on `init.lua`, `src/builder.lua`, `src/art.lua`; stub suite
  `/tmp/opencode/pmx-mounts-test.lua` **11/11 PASS** (mount listing filters non-mount key items,
  names, "Mounts" category, search, no target prompt, `/mount "Fenrir"` line, no `/ma` regression,
  slot art for any mount name, and the `icon_map` path still used for others). **Not in-client
  verified.**
- **Limit:** all mounts use the chocobo glyph, because the client only has **two** mount icons
  (chocobo `mnt_chco` = 86, generic `mnt_mons` = 87) for all 39 mounts — there is no per-mount art.
  `res.mount` also returns only the name (the icon index is not exposed to Lua), which is why the
  icon is a shipped PNG rather than read at runtime.

## ARCHIVED 2026-11-24 — `XIV Minimap` (abandoned, in `archive/`)

The custom minimap fork was removed from `temp/` and moved to `archive/` on the user's instruction
(all versions `0.1.0` … `0.3.0`). Kept for the record:

### WIP — `XIV Minimap_0.3.0.zip` (new, not approved)

A fork of the bundled **Minimap** mod that also shows the game's own teleport-point **marker
icons** (Home Point / Survival Guide / Waypoint / Atmos / Up / Down), icons only, no names.

- **Why it draws the map itself:** the `map` element draws only coloured dots, and a mod's HUD
  elements draw **under every window**, so icons cannot overlay the native minimap. It draws the
  map (`hud.map`), the radar's dots (`hud.rect`), the icons (`hud.image`) and the title
  (`hud.text`).
- **0.2.0 — the Size slider:** layout units, default 211 = the client's Medium.
- **0.3.0 — the mockup's panel + moving:** the in-game-style panel (rounded translucent surface
  fill, bronze border, gold inner line, slim header with the fold knob + gold title, the gold jewel
  on the docked edge, the map filling the frame). **Movable**: drag the panel (kept in account
  storage) and/or the new **Offset X / Offset Y** settings; the fold knob's click folds it.
  Markers now **scale with the map** (`native x map/211 x Marker size`) instead of a fixed size, so a
  bigger minimap keeps their proportion. Settings: on, size, corner, offset_x, offset_y, markers,
  marker_scale, radar. Checks: stub suite **25/25 PASS**.
- **0.2.2 — marker sizes (corrected):** each marker is drawn at its **native** size (home point
  6x13, guide 12x9, waypoint 10x11, atmos 12x18, up 8x13, down 7x14 logical px, the game's
  `sx = sy = 1`), x the UI scale x the Marker size setting. Before, every marker was forced to the
  same **height** (`side * 0.055`) and **grew with the panel** — the guide ~1.5x too big, atmos too
  small.
- **0.2.1 — the frame (corrected):** the minimap is an **edge window**, so its frame is
  `edge_frame_shape` (Pack draws none), **not** the `window_normal` nine-slice: a rounded `surface`
  fill + 2 px `bronze` border + 1 px gold line at 4 px + the gold **jewel** on the docked edge + a
  gold heading with the fold knob. Also fixed: `geom()` had dropped `corner`, so the knob/jewel/
  title drew on the wrong side.
- **0.2.0 — the shake:** marker/dot positions were computed from `game.map_pos`, which returns
  **rounded whole map pixels**, so they jumped 1 px as you moved. They are now computed from
  `px_per_unit` in floats; the frame/map rect is still snapped to whole pixels so the static frame
  stays crisp.
- **Bundled from the game itself:** `data/teleport_points.lua` — all 576 points, 12 kinds, by zone,
  from file id `55504` (verified against the client's own parser); `img/*.png` — the six marker
  icons cropped from the `menu keytops3` library (the art the map window draws), rendered 3x
  bilinear.
- **Permissions:** `input.capture` (the wheel). Keep the stock **Minimap** mod **off**.
- **Checks:** `luac5.4 -p` clean; `tests/minimap.lua` stub suite **25/25 PASS**. Not in-client
  verified.
- **Limits:** HUD draws under windows (so it hides behind a window over its corner); it does not
  reproduce the stock minimap's edge-window chrome (dock, fold, Wide Scan); markers show only where
  `game.map_pos` has a map.

## APPROVED 2026-11-24 — promoted to `latest/`

Promoted on the user's instruction ("delete Swing Timer, move everything else to latest").
`temp/` now holds no WIP zips. Old versions moved to `archive/`: `XIV Cast Bar_1.2.7`,
`XIV Enemy Info_1.0.4`, `XIV Player Bars_1.2.7`, `XIV Target Bar_1.2.13`. Swing Timer was
removed from temp (kept at `archive/Swing Timer_1.0.3.zip`), not promoted.

- **Target Cycle XIV_0.1.0.zip** (new mod, not a replacement) — left/right pad cycles **enemies
  only** while engaged (own motion status) or within `aggro_window` (default 8 s) of a completed
  hostile action against you; otherwise native; up/down never intercepted. `actions` +
  `input.capture`. Reviewed 2026-11-24: 29-case sandbox all PASS; manifest/API verified against the
  client source. **Open design questions:** while engaged it calls `/attack <enemy>` (switches the
  attack target) rather than only selecting; target-lock falls back to native; the `reference == nil`
  path (current target behind the camera) picks the wrong end.

> **Promoted 2026-11-24:** `XIV Party List_1.2.18.zip` (member cast bar → MP bar + ~35% shorter)
> moved to `latest/`; old `XIV Party List_1.2.17.zip` → `archive/` (bytes verified,
> sha256 `64aadd55…73c29f1`).

- **XIV Player Bars_1.2.8.zip** — max HP/MP no longer stay stale after a max-reducing debuff expires.
  The client's `hp_max`/`mp_max` can keep the reduced value; `src/vitals.lua` now reconciles the max
  from the live `hp`/`hpp` (and `mp`/`mpp`) exactly like the party window's `track_hp_max`
  (`effective_max`), so a half-HP bar reads half again once the debuff drops. Embedded `_m18_00`
  regenerated in sync.
- **XIV Enemy Info_1.0.5.zip** — the weakness icon row now shows **only elemental icons**; physical/
  impact entries (which have no element PNG) are skipped instead of drawn as coloured badges. The
  drops/weakness detail panel still lists physical as text. Change in `init.lua` (this mod has no
  embedded chunks).
- **XIV Cast Bar_1.2.8.zip** — the bar redrew only at 20 Hz (`timer.every(0.05)`), so the fill
  stepped. It now draws on every frame (`events.on("frame", tick)`); the renderer already sends
  deltas and early-returns when unchanged, so frame-rate is cheap and smooth.
- **XIV Target Bar_1.2.15.zip** — enemy cast bar is **exactly 25% of the HP bar's width**
  (right-aligned to its right edge, below the weakness icons); the spell name/time are a **separate
  line directly below the bar** (left-aligned at its left edge), not to the right of it.
- **~~Swing Timer_1.0.3.zip~~** — *(removed from temp 2026-11-24 on the user's instruction, not
  promoted; kept at `archive/Swing Timer_1.0.3.zip`.)* auto-attack delay counts **dual wield**, **buff haste** (Haste/Haste II,
  March, Hastega, BLU spells, Indi/Geo, Embrava, Hasso, Haste Samba, Desperate Blows, Spirit Surge),
  **Slow**, and the specials **Hundred Fists** and **Blitzer's Roll**; passives by level (DW, Martial
  Arts) and merits auto-max at main 75+ / MA at 99+. Exactly **5 config fields**: `on`, `dw_gear`,
  `gear_haste`, `gear_magic_haste` (permanent gear: instrument, bell, Haste Belt, Hydra Tights),
  `ja_haste` (Hasso gear, Wyvern).

Checks: `luac5.4 -p` clean; `/tmp/opencode/test_vitals_weak.lua` — 12 checks PASS (stale reduced max
restored, during-debuff stays reduced, correct base kept, MP-less layout, preview with no percent;
physical badge branch gone, elemental PNG still drawn). `/tmp/opencode/test_three.lua` — 21 checks
PASS (frame-rate draw, 25% strip + name below, DW trait tiers and formula: 240+240@10%→3.6 s,
225+175@25%→2.5 s, H2H 530/60). **Not in-client verified.**

## APPROVED 2026-11-23 — four fixes promoted to `latest/`

Promoted on the user's instruction ("move current temp to latest"), bytes verified, old versions
moved to `archive/` (`XIV Buff Bar_0.1.7`, `XIV Party List_1.2.16`, `XIV Target Bar_1.2.12`,
`XIV Aggro List_1.2.8`). `temp/` now holds no WIP zips.

- **XIV Buff Bar_0.1.8.zip** — two changes from the approved 0.1.7: (1) the countdown used to vanish
  at ≤5 s; it now shows down to 1 s (hidden only at 0). (2) the blink now fires under **3 s**
  instead of 15 s. Change in `src/bar.lua` (`time_label` + `refresh_labels` blink threshold).
- **XIV Party List_1.2.17.zip** — the player's own row used to show debuffs only; it now shows
  **nothing** (the buff bar covers all self statuses). Other members unchanged. Change in `init.lua`
  `draw_statuses` (the entry file — not in the embedded `_m18_` chunks, which are untouched).
- **XIV Target Bar_1.2.13.zip** — two changes: (1) the enemy cast bar was a full-width strip; it is
  now a compact **quarter-width** bar right-aligned to the HP bar's right edge, below the weakness
  icons / status block, with the spell name tucked to its left. (2) **Enemy target-of-target** now
  works via a self-contained last-hit tracker in `src/combat.lua` (records the first recipient of each
  completed hostile action, 8 s expiry) used as a fallback when the mob has no facetarget — it does
  NOT call the Aggro mod, so ToT works with Aggro disabled. Changes in `init.lua` + `src/combat.lua`
  (embedded `_m18_11` kept in sync).
- **XIV Aggro List_1.2.9.zip** — orbs are now exactly two: **red** = the mob's last action hit you,
  **yellow** = it hit anyone else (now including players outside your party; those rows no longer
  vanish). There was never a green orb (the green is the current-target row highlight, left as-is).
  Changes in `src/observer.lua` + `init.lua` tooltips (embedded `_m18_00` regenerated in sync).

Checks: `luac5.4 -p` clean; 20-check + 14-check logic tests (`/tmp/opencode/test_fixes.lua`,
`/tmp/opencode/test_aggro_tot.lua`). Loose↔embedded Lua byte-verified in sync for the Target Bar and
Aggro mods. **Not verified in the client by the assistant** — install/test on device. Promoted to
`latest/` with old versions in `archive/`.

---

> **Historical — status-art / RDM buffs, APPROVED and promoted to `latest/`.** The user approved both mods
> ("I approve, move them to latest"); `XIV Status Art_0.1.0.zip` and `XIV RDM Buffs_1.2.0.zip`
> now live in `latest/` (bytes verified, sha256 `2cbdd325…bb09d5` and `a0cc71f5…53d1`). All `latest/` zips were renamed to **`<name>_<version>.zip`** (manifest `name`,
> spaces kept, trailing `XIV` moved to the front, `/`→`-`, core version `major.minor.patch` with no
> `+build` suffix). In-game display names are unchanged. The look was confirmed against a faithful recreation
> (`xiv-prep/preview/recreated.html`) and both mods pass their stub suites; promotion is by user
> approval. See `mainmmm/MODERN-UI-WINDOWS.md` for the full how-to and the capability boundaries
> (a native window's canvas has no image command; rectangular icons need a HUD overlay).
>
> **1.2.0 change:** the RDM window's icons were the client's fixed 22px list cell (small even in
> Fill). The rows are now drawn in a **canvas inside the same native frame** so the status icons can
> be larger — **Icon Size** setting, default **28px** (the buff bar uses 32). Click a row to cast it;
> Cast All / Cancel buttons and the native frame/docking/folding are unchanged.
>
> **Art delivery (verified):** the HUD mods (buff bar / party list / target bar / enemy info) draw
> their **own bundled status PNGs** via `hud.image` (3:4 slots); `xiv-status-art` does not touch
> those. The art mod swaps the **client's** status sprites (`ui.skin.sprite`), reaching stock Timers,
> the RDM canvas, native lists and the mods' `hud.icon kind="status"` fallbacks. Keep both the art
> mod and the mods' PNGs — they cover different surfaces and do not conflict; removing the PNGs would
> force square fallback icons with gaps.

## The approach (changed)

The lists keep the **client's own windows** — native frame, rows, fonts, docking, folding, resize.
Our icons get in by replacing the pack's status sprites (`ui.skin.sprite`), not by drawing UI.

Key fact that makes this work: the client resolves a status id to a **shared sprite name** through
`assets/modern/status_map.tsv` (639 ids → 233 sprites; ids that share a retail image share one
sprite). So replacing the *mapped name* covers every id that points at it. The earlier "176 of 462"
figure was wrong — it intersected raw ids instead of mapped names. By mapped name, **all 462 ids our
art covers are swappable**, plus 55 more that share those images (517 of 639 total). The remaining
122 ids keep the client's own icons because we have no art for them.

The native cell is **square** (Timers 24, list 22). Our art is 3:4, so it is either:
- **Fit** — kept at 3:4, centred (narrower inside the square cell, undistorted);
- **Fill** — stretched to the square cell, matching the native icon size (25% vertical squash).

The RDM window (1.2.0) draws its own rows in a canvas, so its icons are not bound to the 22px list
cell — the **Icon Size** setting picks the square side (default 28). Timers stays on the stock 24px
cells (enlarging those would need a Timers fork or a whole-panel scale).

## XIV Status Art_0.1.0.zip  (new)

Overrides the 181 mapped status sprite names with our art. Settings: **on**, and **Icon fit**
(Fit / Fill). Unloading restores the pack's art (the client forgets a mod's skin on unload).
Needs `ui.native` (the gate for `ui.skin.sprite`). No UI of its own.

- `src/art_map.lua` — sprite name → our icon number (lowest status id wins where retail shares one).
- `img/fit/*.png`, `img/fill/*.png` — 133 icons each, 64×64.
- 28 retail-shared groups show one representative icon (Haste II/III → Haste icon, Refresh II/III →
  Refresh icon, etc.) — the same sharing the client already uses.

Checks: `luac5.4` clean; 7-check stub test (overrides all 181 names, Fit/Fill paths, off resets,
missing pack sprite skipped). **Not verified in the client.**

## XIV RDM Buffs_1.2.0.zip  (reworked)

The vanilla **RDM Buffs** job/casting logic verbatim (wanted buffs, sub-job Utsusemi/Reraise/
Sublimation, Cast All order, recast/MP guards, `/buffs`). The window keeps its **native edge frame,
title, heading and Cast All / Cancel buttons**.

The rows are drawn in a **canvas** (`type="canvas"`) instead of the client's `list`, because the
native list icon is hard-coded to 22px and can't be enlarged. The canvas draws each row's **status**
icon at the **Icon Size** setting (default 28px, range 16–48), so the XIV Status Art mod's Fill/Fit
art shows bigger. Row name/note use the native fonts and colours; the hovered row gets a Gilt-style
gold band, rules and diamond. A **left click casts that row** (rows on recast or without MP are dim
and ignored); right click does nothing.

Trade-off: a canvas is not a keyboard cursor stop, so **Up/Down no longer walk the rows** — Enter
still fires the focused button (Cast All), and the mouse clicks/hovers rows. Keep the vanilla
"RDM Buffs" off; XIV Status Art supplies the icons (without it the rows show the client's status art).

Checks: `luac5.4` clean; 26-check stub test (`test_canvas.lua`: canvas width 236, icon size 28/40,
row positions, hover gold band + leave clears, left click casts spell on `<me>`, ability row, recast
row skipped, right click ignored, Cast All, all-up line, non-RDM closes, `/buffs`). **Not verified in
the client.**

## Timers — no fork needed

The stock `timers--2.0.6-perf.1.sections.1.zip` (in `latest/`) already builds buff/debuff rows with
`{kind="status", id=…}`, so the override reaches it. The earlier drawn-block fork
(`timers--2.0.7-xiv-icons.1`) is superseded → `archive/`.

## Install / test

1. Add **xiv-status-art** and **xiv-rdm-buffs** (1.2.0); keep stock Timers; keep vanilla RDM Buffs off.
2. Restart. Check: native windows unchanged; icons are our art; try **Icon fit** Fit vs Fill.
3. In the RDM window, try **Icon Size** (default 28; raise toward 32 to match the buff bar). Hover a
   row (gold highlight), left click a row to cast it, Cast All / Cancel still work.
4. Report icon shape/size, and whether any list looks wrong.

## Preview

`xiv-prep/preview/recreated.html` (http://127.0.0.1:8781/recreated.html) is the **confirmed** faithful
recreation of the native windows (RDM Buffs edge list + Timers cells) over the game world at 85%
opacity, rendered by `preview/render_native.py` from the client's own algorithm and assets. The
earlier `native.html` (mock frame) and `native_window.html` (wrong CSS reconstruction) are superseded.

## Also

`mainmmm/vanilla/` — the 69 upstream mods this client does not have installed, from
`lenonk/vana-client` at commit `b0f0569`, with its own README.