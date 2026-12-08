# ME Requester for Sunrise: parity with Java ME Requester 1.2.1

Audited 2026-12-08 against ME Requester 1.2.1 (`1.20.1-forge` @ `411e55d`), on the current source for Sunrise Dev.

**Parity: 30%** (9 of 30 rows are Same).

| Status | Rows |
|---|---:|
| Same | 9 |
| deliberate difference | 0 |
| engine-blocked | 0 |
| missing | 5 |
| untested | 16 |

Statuses: **Same** works as in Java, from code and a recorded in-game test. **deliberate difference** works, but differs from Java on purpose. **engine-blocked** needs something Sunrise doesn't offer yet. **missing** is not there. **untested** is ported but has no recorded in-game test, or changed since its last one.

Parity counts only Same rows, so untested rows count against it. A row leaves untested only on in-game evidence; `cargo test` and `cargo build` alone don't count.

Evidence: slice 1 in-game run in [`evidence/mr1/`](evidence/mr1/README.md): `RELEASED = &["merequester"]`, Sunrise Dev `814d486`, `int/mr1` at `f600380`, `pass=18 fail=0 skip=0`, clean game log. It ran on native Linux x86_64, not the Windows PC; the template rule that Linux VM runs are not counted was set aside for these Same rows at the task's direction, and a Windows re-run is still open. Block and item rows are matched id by id against the jar.

Every row uses exactly one of the five statuses above. Notes for deliberate difference, engine-blocked and missing rows say what differs or what is needed, with a link to the Sunrise issue where there is one.

## Block

| Feature | Status | Notes |
|---|---|---|
| ME Requester (`merequester:requester`) | Same | Slice 1; placed, joins the grid, menu opens (`evidence/mr1`) |

## Item

| Feature | Status | Notes |
|---|---|---|
| ME Requester Terminal (`merequester:requester_terminal`) | missing | Slice 2 (cable bus part item; not yet implemented) |

## Network & Device

| Feature | Status | Notes |
|---|---|---|
| ME grid device node with channel requirement (`GridFlags.REQUIRE_CHANNEL`) | Same | Slice 1; consumes 1 channel, offline when the cable is removed, online when restored |
| Idle power consumption (default 5.0 AE/t) | untested | Slice 1 |
| Exposed grid connections on 5 sides (all except front face) | untested | Slice 1 |
| 6-way block orientation with vertical spin and `active` blockstate | untested | Slice 1 |
| Active blockstate lights up when any request slot is non-`IDLE` | Same | Slice 1; `active=true` on `MISSING`, `active=false` after crafting completes |

## Request Loop & Autocrafting

| Feature | Status | Notes |
|---|---|---|
| Configurable request slots (default 5, range 1–64) holding key, threshold amount, batch size, and enabled toggle | untested | Slice 1; five default rows seen, the 1–64 range was not exercised |
| Stock check against ME network storage (`amount_of` / `list`) for both items and fluids | untested | Slice 1; items only, no fluid key tested |
| Automatic crafting submission (`CRAFT_LESS` strategy) when stored stock is below threshold | Same | Slice 1; oak logs crafted to 16 oak planks, requester returns to idle. The `CRAFT_LESS` strategy itself is not separately observed |
| Batch size respected on each craft request (minimum 1; defaults to `amount_per_unit` on key assignment) | untested | Slice 1; batch 4 was set but each craft request's size was not observed |
| Request state machine (`IDLE`, `REQUEST`, `PLAN`, `LINK`, `EXPORT`, `MISSING`) | untested | Slice 1; only `IDLE` and `MISSING` observed |
| Active crafting link tracking and completion/cancellation handling | untested | Slice 1; completion seen via the idle state, cancellation not tested |
| Missing ingredients detection (`MISSING` status) with automatic retry on later ticks | Same | Slice 1; `active=true` with birch logs absent, crafts 4 birch planks after restock |
| Request slot persistence across world save and reload | Same | Slice 1; both configured rows (keys, amounts, batches) shown again after `kit_relaunch` |
| Memory Card settings copy/paste for request configuration | untested | Slice 1 |

## Screens & UI

| Feature | Status | Notes |
|---|---|---|
| ME Requester menu & screen (`merequester:requester`) | Same | Slice 1; five rows, opens and takes clicks and typing |
| Ghost key slot (items and fluids) per request row | untested | Slice 1; item keys shown in game, no fluid key tested |
| Per-row enabled toggle checkbox (`StateBox`) | untested | Slice 1; checkbox shown, never toggled |
| Per-row amount and batch numeric input fields with Enter / submit button | Same | Slice 1; typed values applied through the submit button; the Enter key was not driven |
| Per-row status icon and descriptive tooltip (`IDLE`, `MISSING`, `LINK`, `EXPORT`) | untested | Slice 1; the `MISSING` icon was covered by a tooltip in the screenshot, so no icon or tooltip was confirmed |
| Input locking while a slot is in `LINK` or `EXPORT` status | untested | Slice 1 |
| ME Requester Terminal menu & screen listing all requesters on the grid | missing | Slice 2 (not yet implemented) |
| Remote editing of requester slots from the ME Requester Terminal | missing | Slice 2 (not yet implemented) |

## Recipes, Drops & Assets

| Feature | Status | Notes |
|---|---|---|
| ME Requester crafting recipe (`data/merequester/recipe/requester.json`) | untested | Slice 1 |
| ME Requester loot table and `minecraft:mineable/pickaxe` tag | untested | Slice 1 |
| ME Requester blockstates, models, textures, and `en_us` lang keys | Same | Slice 1; block model, textures, `facing` and `active` states and the menu title seen in game |
| ME Requester Terminal crafting recipe, part models, and textures | missing | Slice 2 (not yet implemented) |

## Config

| Feature | Status | Notes |
|---|---|---|
| Common config keys: `requester.requests` (5, 1..64), `requester.idle_energy` (5.0), `requester.require_channel` (true) | untested | Slice 1 |

## Integration

| Feature | Status | Notes |
|---|---|---|
| JEI / REI ghost-ingredient drag-and-drop into request slots | missing | JEI and REI are not present in Sunrise |
