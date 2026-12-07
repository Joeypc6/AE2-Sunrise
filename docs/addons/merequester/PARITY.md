# ME Requester for Sunrise: parity with Java ME Requester 1.2.1

Audited 2026-12-08 against ME Requester 1.2.1 (`1.20.1-forge` @ `411e55d`), on the current source for Sunrise Dev.

**Parity: 0%** (0 of 30 rows are Same).

| Status | Rows |
|---|---:|
| Same | 0 |
| deliberate difference | 0 |
| engine-blocked | 0 |
| missing | 1 |
| untested | 29 |

Statuses: **Same** works as in Java, from code and a recorded in-game test. **deliberate difference** works, but differs from Java on purpose. **engine-blocked** needs something Sunrise doesn't offer yet. **missing** is not there. **untested** is ported but has no recorded in-game test, or changed since its last one.

Parity counts only Same rows, so untested rows count against it. A row leaves untested only on in-game evidence; `cargo test` and `cargo build` alone don't count.

Evidence: none yet (`tests/addons/merequester/ingame.sh` slice 1 and slice 2 tests pending). Linux VM runs are not counted as evidence; in-game tests count only on the Windows PC. Block and item rows are matched id by id against the jar.

Every row uses exactly one of the five statuses above. Notes for deliberate difference, engine-blocked and missing rows say what differs or what is needed, with a link to the Sunrise issue where there is one.

## Block

| Feature | Status | Notes |
|---|---|---|
| ME Requester (`merequester:requester`) | untested | Slice 1 |

## Item

| Feature | Status | Notes |
|---|---|---|
| ME Requester Terminal (`merequester:requester_terminal`) | untested | Slice 2 (cable bus part item) |

## Network & Device

| Feature | Status | Notes |
|---|---|---|
| ME grid device node with channel requirement (`GridFlags.REQUIRE_CHANNEL`) | untested | Slice 1 |
| Idle power consumption (default 5.0 AE/t) | untested | Slice 1 |
| Exposed grid connections on 5 sides (all except front face) | untested | Slice 1 |
| 6-way block orientation with vertical spin and `active` blockstate | untested | Slice 1 |
| Active blockstate lights up when any request slot is non-`IDLE` | untested | Slice 1 |

## Request Loop & Autocrafting

| Feature | Status | Notes |
|---|---|---|
| Configurable request slots (default 5, range 1–64) holding key, threshold amount, batch size, and enabled toggle | untested | Slice 1 |
| Stock check against ME network storage (`amount_of` / `list`) for both items and fluids | untested | Slice 1 |
| Automatic crafting submission (`CRAFT_LESS` strategy) when stored stock is below threshold | untested | Slice 1 |
| Batch size respected on each craft request (minimum 1; defaults to `amount_per_unit` on key assignment) | untested | Slice 1 |
| Request state machine (`IDLE`, `REQUEST`, `PLAN`, `LINK`, `EXPORT`, `MISSING`) | untested | Slice 1 |
| Active crafting link tracking and completion/cancellation handling | untested | Slice 1 |
| Missing ingredients detection (`MISSING` status) with automatic retry on later ticks | untested | Slice 1 |
| Request slot persistence across world save and reload | untested | Slice 1 |
| Memory Card settings copy/paste for request configuration | untested | Slice 1 |

## Screens & UI

| Feature | Status | Notes |
|---|---|---|
| ME Requester menu & screen (`merequester:requester`) | untested | Slice 1 |
| Ghost key slot (items and fluids) per request row | untested | Slice 1 |
| Per-row enabled toggle checkbox (`StateBox`) | untested | Slice 1 |
| Per-row amount and batch numeric input fields with Enter / submit button | untested | Slice 1 |
| Per-row status icon and descriptive tooltip (`IDLE`, `MISSING`, `LINK`, `EXPORT`) | untested | Slice 1 |
| Input locking while a slot is in `LINK` or `EXPORT` status | untested | Slice 1 |
| ME Requester Terminal menu & screen listing all requesters on the grid | untested | Slice 2 |
| Remote editing of requester slots from the ME Requester Terminal | untested | Slice 2 |

## Recipes, Drops & Assets

| Feature | Status | Notes |
|---|---|---|
| ME Requester crafting recipe (`data/merequester/recipes/requester.json`) | untested | Slice 1 |
| ME Requester loot table and `minecraft:mineable/pickaxe` tag | untested | Slice 1 |
| ME Requester blockstates, models, textures, and `en_us` lang keys | untested | Slice 1 |
| ME Requester Terminal crafting recipe, part models, and textures | untested | Slice 2 |

## Config

| Feature | Status | Notes |
|---|---|---|
| Common config keys: `requester.requests` (5, 1..64), `requester.idle_energy` (5.0), `requester.require_channel` (true) | untested | Slice 1 |

## Integration

| Feature | Status | Notes |
|---|---|---|
| JEI / REI ghost-ingredient drag-and-drop into request slots | missing | JEI and REI are not present in Sunrise |
