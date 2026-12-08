# ExtendedAE — Slice 3b Spec (`eae3b`): Extended Machines and Storage

This spec covers Slice 3b of the port of GlodBlock's **ExtendedAE** (`1.20.1-forge` @ `35d6c10`, version
`1.20-1.4.22-forge`, LGPL-3.0), the same upstream commit as Slices 1 to 3a. Slice 3b adds the ten blocks and one
item that `PARITY.md` lists as "Slice 3b": `ex_drive`, `drive_upgrade`, `ex_molecular_assembler`, `ex_inscriber`,
`ex_charger`, `ex_io_port`, `crystal_fixer`, `caner`, `circuit_cutter` and `ingredient_buffer`.

Plan node `eae3b-spec`. Base: `int/eae3` @ `38ca363` (Slice 3a integrated, API 1.3). All `file:line` references
are to that commit. Upstream paths are under `src/main/java/com/glodblock/github/extendedae/` unless they start with
`assets/` (under `src/main/resources/`).

## 0. Scope and verdict

All ten ids stay in 3b. They split into two groups by how upstream builds them, and the port keeps that split:

| Upstream builds it as | Ids | Port |
|---|---|---|
| A subclass of an AE2 block entity (`TileExDrive extends DriveBlockEntity`, `TileExIOPort extends IOPortBlockEntity`) | `ex_drive`, `ex_io_port` (+ `drive_upgrade`, which swaps a drive in place) | **Core host variants** (`HostKind::Drive`, `HostKind::IoPort`), as Slice 1 did for the provider and interface |
| Its own block entity that AE2's crafting reaches through `ICraftingMachine` | `ex_molecular_assembler` | **Core host variant** (`HostKind::MolecularAssembler`): Sunrise's assembler is virtual inside `autocraft.rs` (§3.3), so there is nothing an addon could subclass |
| Its own block entity (`AENetworkPowerBlockEntity` / `AENetworkInvBlockEntity` / `AEBaseBlockEntity`) | `ex_inscriber`, `ex_charger`, `crystal_fixer`, `caner`, `circuit_cutter`, `ingredient_buffer` | **Self-contained addon block entities** on `mod_api` + `crate::api::{device, storage}`, plus a small read-only `crate::api::machines` seam for AE2's inscriber and charger recipes and item charge, a crank seam, and (caner only) a crafting-machine push seam |

Distinct constraints, with evidence (decisions in §10):

- **`ex_molecular_assembler` is the one heavy core change.** Sunrise keeps one assembler job per position:
  `assembling: HashMap<(&'static str, Pos), Asm>` (`src/autocraft.rs:325`), `free_assembler` compares the raw id
  (`:630-635`), and `busy_asm` is a `HashSet<Loc>` (`:679`). Eight jobs per block means re-keying that map by
  `(Loc, thread)` at 12 sites in one 2,400-line file that also holds the CPU's job routing. It can be split off as
  3b-2 without blocking anything else (**D-2**).
- **`caner` needs the pattern.** Upstream's `TileCaner.pushPattern` (`common/tileentities/TileCaner.java:461-536`)
  reads the processing pattern (fluid + one container in, one filled container out) and remembers the eject side. In
  Sunrise a processing push only inserts through capabilities (`src/autocraft.rs:866-900`), so the caner never sees
  the pattern. A one-call-site `CraftingMachine` seam fixes that (**D-3**).
- **`circuit_cutter`'s `cutter/silicon` recipe needs `c:storage_blocks/silicon`**, which is `extendedae:silicon_block`,
  a Slice 3e item (`util/EPPTags.java:18`). That one recipe ships with 3e. `cutter/accumulation` needs MEGA Cells
  (`datagen/EPPRecipeProvider.java:721-727`) and never ships.
- **`ingredient_buffer` has no grid node** (`TileIngredientBuffer extends AEBaseBlockEntity`) and is not 36 items + 4
  tanks: it is 36 generic slots, each an item stack or up to 64,000 mB of one fluid (`TileIngredientBuffer.java`
  constructor). It needs its own `ITEMS` and `FLUIDS` handlers over one slot list (**D-4**).
- No SDK gap blocks any id. Verified in the pinned SDK: `ItemPlace::BlockEntity { level, pos, side, slot }` with the
  `ITEM_FLUIDS` capability (`sunrise-mod-vocab/src/block/item_place.rs:92-99`, `block/fluid_util.rs:354-366`) for the
  caner; `LevelRef::set_block` (used at `src/spatial.rs:249`) for the crystal fixer; `register_recipe_type` +
  `register_raw_recipe_serializer` (used at `src/addons/advanced_ae/recipes/mod.rs:44-47`) for the cutter;
  `block_entity_capability_before_game(&ITEMS | &FLUIDS, …)` (used at `src/devices.rs:105-115`) for the buffer.

## 1. Verified upstream facts

Read at `35d6c10`: `common/tileentities/{TileExDrive, TileExIOPort, TileExMolecularAssembler, TileExInscriber,
TileExCharger, TileCrystalFixer, TileCaner, TileCircuitCutter, TileIngredientBuffer}.java`,
`common/me/{CraftingThread, InscriberThread, Crankable}.java`, `common/blocks/Block*.java`,
`common/items/{ItemUpgrade, ItemDriveUpgrade}.java`, `container/Container{ExDrive, ExMolecularAssembler, ExInscriber,
ExIOPort, Caner, IngredientBuffer, CircuitCutter}.java`, `client/gui/Gui*.java`, `client/model/ExDrive*.java`,
`client/button/EPPIcon.java`, `util/{FCUtil, EPPTags}.java`, `util/recipe/RecipeExecutor.java`,
`recipe/CircuitCutter*.java`, `common/EAERegistryHandler.java:204-254`, `common/EPPItemAndBlock.java:104-237`,
`datagen/EPPRecipeProvider.java`, `assets/ae2/screens/*.json`, `assets/expatternprovider/**`.

### 1.1 Blocks and their machines

| Id | Upstream TE (base) | Grid node | Slots / tanks | Cards (`Upgrades.add`) | Mechanics |
|---|---|---|---|---|---|
| `ex_drive` | `TileExDrive extends DriveBlockEntity` | AE2 drive's | 20 cells (`getCellCount() = 20`) | none | AE2's drive with 20 slots. Client stream packs 20 cell states at 3 bits each, online at bit 61, then 20 item ids. Orientation `full()`. Opens `ex_drive` menu; priority tab. |
| `drive_upgrade` (item) | `ItemDriveUpgrade extends ItemUpgrade` | — | — | — | `useOn` a `DriveBlockEntity`: places `ex_drive` with the old state's shared properties and `FCUtil.replaceTile` (data kept), shrinks the stack by 1. Reached on a sneak-use (an unsneaked use opens the drive). |
| `ex_io_port` | `TileExIOPort extends IOPortBlockEntity` | AE2 IO port's | 6 in, 6 out (AE2's) | speed 5, redstone 1 (5 slots, `UpgradeInventories.forMachine(EX_IO_PORT, 5)`) | Items a tick: `2048 × [1, 2, 8, 32, 128, 512][speed cards]`. Rest is AE2's tick (fullness mode, redstone, `matchesFullnessMode`). Blockstate `powered`. |
| `ex_molecular_assembler` | own (`AENetworkInvBlockEntity`, `ICraftingMachine`) | requires channel, idle 0 | 8 threads × (9 grid + 1 output) | speed 5 | `MAX_THREAD = 8`. `pushPattern` gives the job to the first free thread. A thread's progress a tick by speed cards: `+userPower(t, bonus, tax)` with `(bonus, tax)` = `(20,1.0) (26,1.3) (34,1.7) (40,2.0) (50,2.5) (100,5.0)` — twice AE2's per-tick bonus (10, 13, 17, 20, 25, 50); a craft at 100. NBT `#ct0..#ct7` (`myPlan` pattern, `pushDirection`), `upgrades`. |
| `ex_inscriber` | own (`AENetworkPowerBlockEntity`) | requires channel, idle 0; not on its front | 4 threads × (top, bottom, middle, output); internal 1,600 AE | speed 4 | Each `InscriberThread` is AE2's inscriber: 200 steps, speed factor `[2,3,5,10,50]`, `10 × factor` AE a tick from its buffer then the grid; press at step 8 of the smash, end at 16. Settings `INSCRIBER_SEPARATE_SIDES`, `AUTO_EXPORT` (`ConfigManager`), `stacksize` int (1 or 64; slot max stack). Crank from any side but the front. |
| `ex_charger` | own (`AENetworkPowerBlockEntity`) | no channel, idle 0; not on its front | 4 items; internal 3,200 AE | none | No menu: `activate` puts the held item (chargeable or a charger recipe input) into the first empty slot, else pops the first filled slot out toward the front. Per slot: AE2's charge rate × `chargerChargeRate`, buffer first then grid; recipe items turn when the buffer is > 3,199 with 20% chance a run, costing the whole 3,200. Refill: up to 800 AE from the grid while below 3,199 (inside the slot loop, so up to 4×800 a run). `TickRates.Charger`. Crank from any side but the front. |
| `crystal_fixer` | own (`AENetworkInvBlockEntity`) | no channel, idle 0; **back side only** | 1 fuel slot (charged certus quartz crystal only) | none | Ticks every 2..10. When the block in front is `ae2:quartz_block`, `damaged_budding_quartz` or `chipped_budding_quartz` and fuel is there: draw `50 × ticks` AE; if any came, `progress += rand(0..5)` and a 1-in-10 chance to use one fuel. At 100: quartz block → damaged → chipped → flawed (never flawless), progress 0. Otherwise progress 0. No menu: use with an item inserts it, empty hand takes the fuel back. Orientation `facing()`. NBT `progress`. |
| `caner` | own (`AENetworkPowerBlockEntity`, `ICraftingMachine`) | no channel, idle 0; top and bottom only | 1 container item; 1 generic tank (`stuff`, item capacity 0); internal 3,200 AE | none | Mode `FILL`/`EMPTY` (`mode` byte). A pattern push (processing only, both slots empty): FILL needs 2 inputs, one fluid (any amount) and one item ×1, primary output one item ×1; EMPTY needs 1 item ×1 in and 2 outputs (fluid + item ×1). Each tick refills 80 AE, fills or empties through `ContainerItemStrategies` for 80 AE, and when the container equals `target` ejects it (and the tank) to `ejectSide`. NBT `stuff`, `target`, `ejectSide`, `mode`, `emptyKey`. Waterloggable. |
| `circuit_cutter` | own (`AENetworkPowerBlockEntity`) | no channel, idle 0; not front or back | 1 input (insert only), 1 output (extract only); tank 16,000 mB fluid (insert only); internal 8,000 AE | speed 4 | `RecipeExecutor`: 200 progress, `speed = [2,3,5,10,50][cards]`, `10 × speed` AE a tick from its buffer then the grid. Setting `AUTO_EXPORT` (pushes output to any neighbour but another cutter). Blockstate `working`. NBT `upgrades`, `tank_in`, config, recipe context. |
| `ingredient_buffer` | own (`AEBaseBlockEntity`) | **none** | 36 generic slots; fluids 64,000 mB a slot | none | Pure storage exposed as `GENERIC_INTERNAL_INV` and `FLUID_HANDLER` (no item handler). Contents drop when broken. NBT `buffer`. Glass-like, non-occluding. |

### 1.2 Menus and screens (`assets/ae2/screens/*.json`, upstream `Gui*`)

| Menu | Background (`assets/ae2/textures/guis/…`) | Slots | Widgets |
|---|---|---|---|
| `ex_drive` | `ex_drive.png` 176×199 | cells 0–9 at (34,16), cells 10–19 at (109,16), each 2 columns × 5 rows | title (8,6) `gui.expatternprovider.ex_drive`; priority tab (154,0) |
| `ex_ioport` (block `ex_io_port`) | AE2's `io_port.json` | AE2's 6 + 6 | title `gui.expatternprovider.ex_io_port`; toolbox 5 card slots (right −10, bottom 52); left toolbar: fullness, redstone; operation mode as AE2 |
| `ex_molecular_assembler` | `ex_molecular_assembler.png` 176×197 | per page: 3×3 grid at (29,30), output (126,48) | progress bar (148,48) src (148,201,6,18); left toolbar next/previous (`nicons.png` (48,0)/(32,0)); label "Crafting Job %s" |
| `ex_inscriber` | `ex_inscriber.png` 176×187 | per page: top (45,27), middle (63,50), bottom (45,73), output (113,51) | progress bar (135,50) src (135,188,6,18); left toolbar: separate sides, auto export, stack 1/64 (`nicons` (0,16)/(16,16)), next, previous; label "Inscription Job %s" |
| `caner` | `caner.png` 176×170 | tank (46,37), container (109,37) | left toolbar mode (`nicons` FILLED (32,16) / BUCKET (48,16)) |
| `circuit_cutter` | `circuit_cutter.png` 176×170 | input (28,37), tank (46,37), output (109,37) | progress bar (131,36) src (178,36,6,18); left toolbar auto export; tank tooltip `tank_amount` of 16,000 |
| `ingredient_buffer` | `ingredient_buffer.png` 176×192 | 36 at (8,21), 9 columns | title only |

`ex_charger` and `crystal_fixer` have no menu. `nicons.png` is already ported (`assets/extendedae/textures/gui/`).

### 1.3 Recipes (`datagen/EPPRecipeProvider.java`)

| Recipe | Shape | Keys |
|---|---|---|
| `ex_drive` (`:247-256`) | `CDC` / `FEF` | C glass cable (tag), D `ae2:drive`, F fluix dust (tag), E capacity card |
| `ex_drive_upgrade` (`:259-267`) | `C C` / `FEF` | as above, no drive |
| `ex_molecular_assembler` (`:280-290`) | `FAF` / `AEA` / `FAF` | F fluix crystal (tag), A `ae2:molecular_assembler`, E engineering processor |
| `ex_inscriber` (`:292-302`) | `FAF` / `AEA` / `FAF` | F `ae2:inscriber`, A `ae2:storage_bus`, E interface (tag) |
| `ex_charger` (`:304-314`) | `FAF` / `AEA` / `FAF` | F `ae2:charger`, A `ae2:storage_bus`, E interface (tag) |
| `ex_io_port` (`:421-432`) | `ACB` / `CMC` / `BCA` | A logic processor, B engineering processor, C speed card, M `ae2:io_port` |
| `crystal_fixer` (`:434-444`) | `C C` / `I I` / `IFI` | C certus quartz (tag), I iron ingot (tag), F fluix crystal (tag) |
| `ingredient_buffer` (`:234-244`) | `IKI` / `G G` / `IKI` | I iron ingot, K 1k cell component, G `ae2:quartz_glass` |
| `caner` (`:388-398`) | `IBE` / ` P ` | I `ae2:import_bus`, B `ingredient_buffer`, E `ae2:export_bus`, P calculation processor |
| `circuit_cutter` (`:548-563`) | `IGI` / `1C2` / `3T4` | I iron ingot, G quartz glass, C `minecraft:stonecutter`, T `ae2:sky_stone_tank`, 1–4 calculation / engineering / logic / silicon presses |
| `cutter/calculation` (`:704-707`) | cutter | `#c:certus_quartz_blocks` (upstream `forge:storage_blocks/certus_quartz`) + water 100 → 4 printed calculation |
| `cutter/logic`, `cutter/engineering` | cutter | `#c:storage_blocks/gold` / `diamond` + water 100 → 9 printed logic / engineering |
| `cutter/silicon` | cutter | `#c:storage_blocks/silicon` + water 100 → 9 printed silicon — **ships in 3e** |

Cutter recipe JSON (`CircuitCutterRecipeSerializer`): `{"type": "extendedae:circuit_cutter", "item_input":
{ingredient, amount}, "fluid_input": {fluid, amount}?, "output": {item, count}}`. The Sunrise tag
`#c:certus_quartz_blocks` exists (`data/c/tags/item/storage_blocks.json:4`).

## 2. Hard rules (all lanes)

Slices 1–3a rules (`eae1.md` §1, `eae2.md` §1, `eae3.md` §2) apply: the path boundary (`crate::api::…` /
`crate::addons::…` / `mod_api` only), `src/addons/extendedae/mod.rs` edited only by `eae3b-integrate`, `src/api/**`
edited only by `eae3b-seam`, panics on registration errors, upstream pixels byte for byte. In addition:

1. **Nothing registered means AE2 is unchanged.** Every new hook answers AE2's current value with an empty registry,
   and each lane proves it with a unit test (AE2's drive still has 10 slots, the IO port 256 ops and 3 cards, the
   assembler one job and AE2's timings, the crank cap 1,600).
2. **Self-contained machines keep their own NBT** under upstream's key names (`progress`, `mode`, `stacksize`,
   `tank_in`, `buffer`, …) and the internal AE buffer under `internalCurrentPower` (Double), the key the crank and
   AE2's machines already use (`src/net.rs:936-946`).
3. **Grid nodes** are reported each server tick with `api::device::report_device_node` and removed on destroy, as
   the Reaction Chamber does (`src/addons/advanced_ae/reaction/block.rs:148`, `:106`). Sides and channel needs are
   §1.1's.
4. **Power** goes through `api::storage::extract_energy` (grid) and the block's own buffer, multiplied by
   `api::storage::power_usage_multiplier()` where upstream uses `PowerMultiplier.CONFIG`.

## 3. Core seam check

### 3.1 How the five AE2 machines are wired (measured)

`rg '"ae2:<id>"' src --glob '!src/addons/**'` at `38ca363`:

| AE2 id | Raw-id sites | Where the logic lives |
|---|---|---|
| `ae2:drive` | `storage.rs:62`, `:66`, `:1784`; `lib.rs:343`, `:355`; `comparator.rs:36`; `screens.rs:202`, `:390`; `priority.rs:27` (already `base_of`), `:68`; `submenu.rs:832`; `devices.rs:95`, `:1032`, `:1066`, `:1162`; `ticks.rs:146` (already `base_of`) | Mounting: `storage::is_holder`/`holder_slots` (`storage.rs:61-67`) feed the mount loop (`:372`), idle drain (`:879-883`) and the cell looks NBT `cells` (`:888-891`), and `net.rs:485`, `devices.rs:697`. Render: `devices::drive_submit` (`devices.rs:792-832`, 10 cells, 2×5). |
| `ae2:io_port` | `machines.rs:14` (`IO_PORT`), dispatched by `match` at `machines.rs:19`, `:23`, `:34-60`, `:91-95`, `:122-127`, `:151-165`, `:188-240`, `:300-345`; `wrench.rs:273`, `:287-288`; `toolbox.rs:27`; `devices.rs:114` (capability, by `base_of`) | `io_port.rs`: `SLOTS = 15`, `CARD_SLOTS = 3`, `CARD_LIMITS` (`:18-24`), `budget(cards) = 256 << min(cards, 3)` (`:33-35`), tick (`:60-…`). |
| `ae2:molecular_assembler` | `lib.rs:294`, `:304`; `comparator.rs:41`; `toolbox.rs:24`; `wrench.rs:275`, `:290`; `access_term.rs:148`; `eta.rs:294`; `effects.rs:61`; `craft_screens.rs:277`, `:326`; `parts.rs:555`; `autocraft.rs:97`, `:634`, `:1894`, `:2439`, `:2443`; `devices.rs:719`, `:1287`, `:1332` | Virtual: a crafting push picks `free_assembler` (`autocraft.rs:630-635`), pays `ASM_AE × ASM_TICKS` (`:101-102`, `:853-855`), records an `Asm` (`:282-292`) in `assembling` (`:325`), and the CPU credits its outputs at `done` (`:1053-1057`). Screen text `NET_ASM` (`:1894-1904`); progress `assembler_tick` (`:2266-2279`); look `assembling_output` (`:2261`). |
| `ae2:inscriber` | `machines.rs:13`; `inscriber.rs:58`; `lib.rs:424`; `misc_blocks.rs:224`; `transfer.rs:30`, `:159-164`; `toolbox.rs:26`; `wrench.rs:272`, `:286`; `devices.rs:113`, `:1062` | `inscriber.rs`: 8 slots, recipes `recipes`/`find`/`can_insert` (`:57-145`), `task` (`:185`), `speed_factor` (`:39-41`), tick (`:226-…`). |
| `ae2:charger` | `lib.rs:250`, `:424`, `:898`; `world.rs:174`, `:682`, `:699`; `misc_blocks.rs:224`; `effects.rs:62`; `devices.rs:109`, `:455`, `:482`, `:722`; `comparator.rs:38`; `transfer.rs:31`, `:159` | `world.rs`: `charger_result` (`:173`), `chargeable` (`:215`), `charger_items` (`:222`), `charger_done` (`:233`), `charger_use` (`:276`), `charger_takes` (`:303`), `charger_tick` (`:310-360`, one slot, `CHARGER_MAX = 1600`). |

The crank only turns `ae2:charger`/`ae2:inscriber`/`ae2:growth_accelerator` (`misc_blocks.rs:222-228`), capped at
`CRANK_MAX = 1600` (`:216`, `:253`, `:315`).

### 3.2 Verdict per id

- **`ex_drive` → `HostKind::Drive { slots: 20 }`.** Cell mounting, priority, the cell looks and quick-move are grid
  storage, which only core does. Upstream subclasses `DriveBlockEntity`. `drive_upgrade` then reuses
  `api::hosts::upgrade_host` (`src/api/hosts.rs:601-634`), which already keeps item slots and shared state properties
  and requires `base_of(current) == base_of(to)`.
- **`ex_io_port` → `HostKind::IoPort { card_slots: 5, budget }`.** Upstream subclasses `IOPortBlockEntity` and changes
  only the card count and the budget table. A self-contained port would need a new "open any cell item" API and would
  copy `io_port.rs`'s transfer loop; the variant needs neither.
- **`ex_molecular_assembler` → `HostKind::MolecularAssembler { threads: 8, speed: 2 }`.** Crafting pushes reach only
  the virtual assembler. With `speed` scaling AE2's per-tick bonus, AE2's tables fall out exactly: ticks
  `ceil(100 / (bonus × speed))` = `[10,8,6,5,4,2]` at speed 1 (today's `ASM_TICKS`) and `[5,4,3,3,2,1]` at speed 2;
  AE a tick `bonus × tax × speed` = `[10, 16.9, 28.9, 40, 62.5, 250]` at speed 1 (today's `ASM_AE`) and
  `[20, 33.8, 57.8, 80, 125, 500]` at speed 2 (upstream's).
- **`ex_inscriber`, `ex_charger` → self-contained** on a read-only `api::machines` seam: AE2's inscriber recipe match
  and slot rule, AE2's charger recipe and item charge. Upstream does not subclass AE2's inscriber or charger; the
  thread logic, menus and renders are ExtendedAE's, so they belong in the addon (as `eae2.md` D-2 and `eae3.md` D-5
  kept ExtendedAE UI out of core).
- **`crystal_fixer`, `circuit_cutter`, `ingredient_buffer` → self-contained**, no core seam.
- **`caner` → self-contained** plus the `CraftingMachine` push seam (`ICraftingMachine.pushPattern`).
- **Crank** on `ex_inscriber` (cap 1,600) and `ex_charger` (cap 3,200): a `register_crank_target` seam, since
  `takes_crank` and `CRANK_MAX` are raw (`misc_blocks.rs:216-253`).

## 4. Seam amendment (API 1.4): lane `eae3b-seam` (serial, lands first)

**Owns:** `src/api/hosts.rs`, `src/api/menu.rs`, `src/api/machines.rs` (new), `src/api/mod.rs` (only
`pub mod machines;` and `API_VERSION` → `(1, 4)`), `docs/addon-api.md` (new §12 "Amendment eae3b (API 1.4)"), and the
**mechanical `base_of` rebases** below (one expression each, no logic) plus visibility-only changes in
`src/inscriber.rs` and `src/world.rs`. With nothing registered no behaviour changes; `cargo test` stays green.

### 4.1 `src/api/hosts.rs`

```rust
pub enum HostKind {                      // #[non_exhaustive]; new variants
    // ...existing...
    /// An ME drive block (`ae2:drive`) with `slots` cell slots (10 in AE2; a multiple of 10, at most 20).
    Drive { slots: usize },
    /// An ME IO port block (`ae2:io_port`): `card_slots` card slots (3 in AE2), holding up to that many acceleration
    /// cards and one redstone card, and the items a tick by acceleration cards installed, 0..=5
    /// (AE2: [256, 512, 1024, 2048, 2048, 2048]).
    IoPort { card_slots: usize, budget: [i64; 6] },
    /// A molecular assembler block (`ae2:molecular_assembler`): `threads` crafting jobs at once (1 in AE2), each at
    /// `speed` times AE2's per-tick progress and AE (1 in AE2).
    MolecularAssembler { threads: usize, speed: u32 },
}
// base_id:   "ae2:drive" / "ae2:io_port" / "ae2:molecular_assembler"
// base_menu: "ae2:drive" / "ae2:io_port" / "ae2:molecular_assembler"
// is_part false, has_block true; slots(): Drive => Some(slots), others None.
// validate: Drive slots % 10 == 0 && 10..=20; IoPort card_slots 1..=5, budget non-decreasing and > 0;
//           MolecularAssembler threads 1..=8, speed >= 1. Anything other than AE2's values needs `menu`.

/// AE2's `ICraftingMachine`: a block a pattern provider pushes a processing pattern into as a whole.
pub struct PushedPattern<'a> {
    pub definition: &'a AeKey,                 // the encoded pattern item
    pub inputs: &'a [Vec<(AeKey, i64)>],       // per input slot, as pushed
    pub outputs: &'a [(AeKey, i64)],           // primary first
}
pub trait CraftingMachine: Send + Sync {
    /// acceptsPlans() and free now (pushPattern would not refuse for being busy).
    fn accepts(&self, host: &dyn Host, pos: Pos) -> bool;
    /// pushPattern: takes the whole pattern or nothing. `from` is the side facing the provider (ejectionDirection).
    fn push(&self, host: &mut dyn ServerHost, pos: Pos, pattern: &PushedPattern<'_>, from: Direction) -> bool;
}
/// Refused: unknown block (no registered host or addon block entity check: any non-`ae2:` id), a second different
/// machine. Same machine again is Ok.
pub fn register_crafting_machine(block: &'static str, m: &'static dyn CraftingMachine) -> Result<(), ApiError>;

/// ICrankable: a crank turns `block` from any side but its front (`facing` property), adding AE to its
/// `internalCurrentPower` up to `max` (AE2's charger and inscriber: 1600). Refused for an `ae2:` id or max <= 0.
pub fn register_crank_target(block: &'static str, max: f64) -> Result<(), ApiError>;

// In-fork hooks (pub(crate)), empty registry = AE2's answer:
pub(crate) fn drive_slots(block: &str) -> u32;                // 10 for ae2:drive, Drive{slots}, else 1/0 as today
pub(crate) fn io_port_spec(block: &str) -> (usize, [i64; 6]);  // (3, AE2 table)
pub(crate) fn assembler_spec(block: &str) -> (usize, u32);     // (1, 1)
pub(crate) fn crafting_machine(block: &str) -> Option<&'static dyn CraftingMachine>;
pub(crate) fn crank_max(block: &str) -> Option<f64>;           // None: not a registered crank target
```

### 4.2 `src/api/machines.rs` (new; read-only views of AE2's machine rules)

```rust
//! Mirrors appeng.recipes.handlers.InscriberRecipes, InscriberBlockEntity's slot filter, appeng.blockentity.misc
//! .ChargerRecipes, appeng.api.implementations.items.IAEItemPowerStorage.
pub enum InscriberSlot { Top, Bottom, Middle }
pub struct InscriberResult { pub result: ItemStack, pub press: bool }  // press: uses up top and bottom
/// InscriberRecipes.findRecipe (name press included): what top/middle/bottom make; None for no recipe.
pub fn inscriber_recipe(host: &dyn Host, top: Option<&ItemStack>, middle: &ItemStack, bottom: Option<&ItemStack>) -> Option<InscriberResult>;
/// The inscriber's BaseFilter.allowInsert for one slot, given what the three hold.
pub fn inscriber_accepts(host: &dyn Host, slot: InscriberSlot, stack: &ItemStack, held: [Option<&ItemStack>; 3]) -> bool;
/// AE2's speed factor by acceleration cards (2, 3, 5, 10, 50).
pub fn inscriber_speed(cards: usize) -> i32;
/// ChargerRecipes.findRecipe: the charged item id for `item`.
pub fn charger_result(host: &dyn Host, item: &str) -> Option<String>;
/// IAEItemPowerStorage: (stored AE, max AE, charge rate a tick) of a chargeable stack.
pub fn item_charge(stack: &ItemStack) -> Option<(f64, f64, f64)>;
/// Writes `ae` (clamped to max) as the stack's stored AE.
pub fn set_item_charge(stack: &mut ItemStack, ae: f64);
/// AEConfig chargerChargeRate.
pub fn charger_charge_rate() -> f64;
```

Wraps `inscriber::{recipes, find, task, can_insert, speed_factor}` (`inscriber.rs:39-198`) and `world::{charger_result,
chargeable, item_battery, item_power, set_item_power}` / `powered::capacity` (`world.rs:173-233`), made
`pub(crate)` where private. No logic moves.

### 4.3 `src/api/menu.rs`

```rust
pub const IO_PORT_DIRECTION: i32 = crate::io_port::BTN_DIRECTION;
pub const IO_PORT_FULLNESS: i32  = crate::io_port::BTN_FULLNESS;
pub const IO_PORT_REDSTONE: i32  = crate::io_port::BTN_REDSTONE;
/// The open assembler variant's threads as the server last streamed them: per thread its pattern and grid
/// (index, key), progress in percent; None for an idle thread.
pub struct AssemblerJobView { pub pattern: AeKey, pub grid: Vec<(usize, AeKey)>, pub progress: i32 }
pub fn client_assembler_jobs() -> Vec<Option<AssemblerJobView>>;
```

The IO port's menu data stays `[active, mode, full, redstone]` (`io_port.rs:67-70`), read with `client_screen_data()`.

### 4.4 Mechanical rebases in `eae3b-seam` (each `x == "ae2:…"` → `base_of(x) == "ae2:…"`)

`comparator.rs:36`, `:41` (drive slots from `drive_slots`); `priority.rs:68`; `submenu.rs:832`; `lib.rs:294`,
`:343` (`drive_slots`), `:355`; `devices.rs:719` (assembler tick), `:1032`, `:1066`, `:1162` (`drive_slots`);
`wrench.rs:272-290` (card limits by base, plus `extra_cards`); `toolbox.rs:24`, `:27`; `access_term.rs:148`;
`eta.rs:294`; `effects.rs:61`; `craft_screens.rs:277`, `:326`; `parts.rs:555`; `storage.rs:62`, `:66`, `:1784`
(menu via `menu_base`); `misc_blocks.rs:222-253`, `:315` (`crank_max(block)` before the raw arms; cap per target).
These are the only edits in those files this slice.

### 4.5 Seam unit tests

Empty registry: `drive_slots("ae2:drive") == 10`, `io_port_spec("ae2:io_port") == (3, [256,512,1024,2048,2048,2048])`,
`assembler_spec("ae2:molecular_assembler") == (1, 1)`, `crank_max("ae2:charger") == None` and `takes_crank` unchanged.
`register_host` refuses `Drive { slots: 15 }`, `Drive { slots: 20 }` without a menu, `IoPort { card_slots: 0, .. }`,
`MolecularAssembler { threads: 9, .. }`; accepts §5's specs. `register_crafting_machine` and
`register_crank_target` refuse `ae2:` ids and a second different value. `machines::inscriber_recipe` on a test recipe
list equals `inscriber::task`.

## 5. Core lanes (parallel after `eae3b-seam`; disjoint files)

### 5.1 `eae3b-core-drive` — `src/storage.rs`, `src/devices.rs` (drive render only)

- `is_holder`/`holder_slots` (`storage.rs:61-67`) read `base_of` and `drive_slots`, so the mount loop (`:372`), idle
  drain (`:879-883`) and `cells` looks (`:888`) cover 20 slots.
- `drive_submit` (`devices.rs:792-832`): `take(drive_slots(block))`; slots 10..19 draw on the back face (the same
  2×5 layout after a 180° turn about Y, upstream `ExDriveModel.invertTransform`/`getSlotIndex(row, col, 1)`).
- Tests: a 20-slot holder mounts cells 0 and 19; `cells` list has 20 looks; a 10-slot drive's looks are unchanged.

### 5.2 `eae3b-core-io-port` — `src/machines.rs`, `src/io_port.rs`

- `is_machine`, `container_of`, `tick`, `slot_rules`, `menu_button`, `Access`, `handler` match `base_of(block)`;
  `screen`/`screen_draw`/`screen_click`/`screen_tooltip` stay AE2-only (a variant with a menu draws its own).
- `io_port.rs`: `SLOTS`/`CARD_SLOTS`/`CARD_LIMITS` become `slots(block)` = 12 + card_slots, card range
  `12..slots`, speed-card limit `card_slots`, redstone 1; `budget(block, cards) = io_port_spec(block).1[cards.min(5)]`.
- Tests: AE2 budgets unchanged; `IoPort { card_slots: 5, budget: EX }` gives 2048 / 4096 / 16384 / 65536 / 262144 /
  1048576 and 17 slots.

### 5.3 `eae3b-core-assembler` — `src/autocraft.rs` only

- `assembling: HashMap<(Loc, u8), Asm>`, `busy_asm: HashSet<(Loc, u8)>`; `free_assembler` returns `(Pos, u8)` for the
  first thread `< threads(base_of(block))` not busy (`:630-635`, `:719-720`, `:842-855`, `:1053-1057`, `:1180`, `:1574`,
  `:1724`, `:2356`).
- Timing: `BONUS = [10,13,17,20,25,50]`, `TAX = [1.0,1.3,1.7,2.0,2.5,5.0]`; ticks `ceil(100 / (BONUS[c] × speed))`, AE
  `BONUS[c] × TAX[c] × speed × ticks`. `ASM_TICKS`/`ASM_AE` become these at speed 1 (golden test: identical).
- `NET_ASM` (`:1894-1904`): one block per thread (`#t\n` header, then today's lines); AE2's assembler gets thread 0
  only, byte-identical. `assembler_tick` progress (`:2266-2279`) is thread 0's for AE2; `assembling_output` the first
  busy thread's.
- `CraftingMachine` (§4.1): in the processing branch of `push_pattern` (`:866-900`) and in `machines()`/`proc_free`
  and `holds_input` (`:605-628`), a target with `crafting_machine(block)` is asked `accepts`/`push` with the pattern's
  inputs and outputs and the side facing the provider, **instead of** capability inserts; refused → next machine.
- Tests: AE2's existing CPU tests unchanged; an 8-thread variant beside a provider takes 8 crafting jobs in one tick
  and a ninth waits; speed 2 with 5 cards finishes in 1 tick for 500 AE; a registered `CraftingMachine` receives the
  pattern once and capability inserts are not tried.

## 6. Addon lanes (parallel after `eae3b-seam`; each owns its directory)

All under `src/addons/extendedae/`. Each exposes `pub(crate) fn register(r, cx)` (and `forget_all` where it caches),
its id consts private until `eae3b-integrate` swaps them for `crate::addons::extendedae::*`.

| Lane | Owns | Builds | Unit tests |
|---|---|---|---|
| `eae3b-kit` (small, lands before the six self-contained lanes) | `machine_kit/**` | Shared self-contained helpers: facing/orientation from placement (`full`, `facing`), sneaking, open menu, report/remove device node with a side mask relative to facing, internal AE buffer (`internalCurrentPower`), draw AE (buffer first, then grid, × multiplier), eject to neighbours (`FCUtil.ejectInv`), a generic deferred `ResourceHandler` provider (the addon cannot reach `crate::capdefer`). | side masks for each facing; buffer-then-grid draw order; eject skips a given block id |
| `eae3b-drive` | `drive/**`, `upgrades/mod.rs` (one const, one `target` arm, `UPGRADES` entry) | `register_host(HostSpec::new(EX_DRIVE, Drive { slots: 20 }).with_menu("extendedae:ex_drive"))`; `MenuScreen` §1.2 (priority tab via `api::menu::open_priority`); `drive_upgrade`: `("…drive_upgrade", "ae2:drive")` → `ex_drive`, block only | spec; slot positions (0 at (34,16), 19 at (127,88)); upgrade target block-only |
| `eae3b-io-port` | `io_port/**` | `IoPort { card_slots: 5, budget: [2048, 4096, 16384, 65536, 262144, 1048576] }`, menu `extendedae:ex_io_port`; screen on AE2's `ae2:gui/io_port` with a 5-slot side panel and its own title, buttons `IO_PORT_*` | spec; budget table; layout card slots |
| `eae3b-assembler` | `assembler/**` | `MolecularAssembler { threads: 8, speed: 2 }`, menu `extendedae:ex_molecular_assembler`; screen §1.2 with a client-side page (D-5) drawing `client_assembler_jobs()[page]`, 5 card slots | spec; page wrap 0..8; progress bar height |
| `eae3b-inscriber` | `inscriber/**` | 4 threads (`InscriberThread` per thread on `api::machines::inscriber_*`), 20 container slots (4×4 + 4 cards), sided handler (separate sides: top/bottom/sides), settings, `stacksize`, smash animation, render (`client/render/tesr/ExInscriberTESR.java`), crank target 1600 | one thread's 200 steps per speed; press consumes top/bottom; separate-sides extract rules; stack size 1/64 |
| `eae3b-charger` | `charger/**` | 4 slots, 3200 buffer, §1.1 tick, `activate` on use, hopper rules (insert chargeable/recipe input, extract only done), render 4 items (`ExChargerTESR.java`), crank target 3200 | charge per slot; recipe at > 3199 costs 3200; activate order |
| `eae3b-fixer` | `crystal_fixer/**` | §1.1; `level.set_block` the next budding stage; use inserts/takes fuel; Jade-free | stage chain quartz → damaged → chipped → flawed; fuel filter charged crystal only |
| `eae3b-caner` | `caner/**` | 1 container slot + 1 generic tank (items refused), 3200 buffer, mode, `CraftingMachine` impl (§1.1 sanity checks), fill/empty through `ItemPlace::BlockEntity` + `ITEM_FLUIDS`, eject container + tank to `ejectSide`; screen with mode button | FILL accepts (water 1000, bucket ×1 → water bucket ×1); rejects count 2; EMPTY accepts; eject only when `isDone` |
| `eae3b-cutter` | `cutter/**` | recipe type `extendedae:circuit_cutter` + raw serializer, `RecipeExecutor` §1.1, tank 16000 insert-only, 4 speed cards, auto export, `working` blockstate, screen | JSON parse of §1.3 shape; progress/AE by cards; output room check; tank consumed |
| `eae3b-buffer` | `buffer/**` | 36 generic slots, `ITEMS` + `FLUIDS` handlers over them (D-4), drops on break, menu (36 slots drawn with `api::menu::draw_key`, bucket clicks fill/empty a slot) | item and fluid never share a slot; 64000 mB cap; save/load round trip |
| `eae3b-content` | `assets/extendedae/**`, `data/extendedae/**`, `data/minecraft/tags/block/mineable/pickaxe.json` | blockstates, models (`ex_drive` base `extended_drive/extended_me_drive_base.json`; `circuit_cutter_{on,off}`; `ex_io_port{,_on}`), block textures (`caner/`, `circuit_cutter/`, `crystal_fixer/`, `extended_drive/`, `ex_charger*`, `ex_inscriber*`, `ex_io_port_*`, `ex_molecular_assembler`, `ingredient_buffer`), GUI textures (`assets/ae2/textures/guis/{ex_drive,ex_molecular_assembler,ex_inscriber,caner,circuit_cutter,ingredient_buffer}.png` → `assets/extendedae/textures/gui/`), item model + texture `drive_upgrade`, lang keys (`block.*`, `item.drive_upgrade`, `gui.*` of §1.2), loot tables, §1.3 recipes except `cutter/silicon` | JSON parses; every model texture exists; every recipe key resolves |

Cross-lane contracts: menu ids `extendedae:{ex_drive, ex_io_port, ex_molecular_assembler, ex_inscriber, caner,
circuit_cutter, ingredient_buffer}`; GUI sprite ids `extendedae:gui/<name>` from `eae3b-content`; block-state
properties `facing`/`spin` (full), `facing` (crystal fixer), `waterlogged` (caner, ex inscriber), `working`
(cutter), `powered` (ex IO port).

## 7. Lane order

```
eae3b-seam ──► eae3b-core-drive ∥ eae3b-core-io-port ∥ eae3b-core-assembler
           ├─► eae3b-drive ∥ eae3b-io-port ∥ eae3b-assembler ∥ eae3b-content
           └─► eae3b-kit ──► eae3b-inscriber ∥ eae3b-charger ∥ eae3b-fixer ∥ eae3b-caner ∥ eae3b-cutter ∥ eae3b-buffer
                                         all ──► eae3b-integrate ──► eae3b-ingame
```

Fourteen lanes after the seam; no file is shared between parallel lanes. The addon lanes for the three variants need
only the seam's API (their in-game effect needs the core lane too, which `eae3b-integrate` brings together).

## 8. Integration (`eae3b-integrate`)

`src/addons/extendedae/mod.rs`: the modules (`machine_kit`, `drive`, `io_port`, `assembler`, `inscriber`, `charger`,
`crystal_fixer`, `caner`, `cutter`, `buffer`); eleven id consts (documented "slice 3b"); `SLICE_IDS` grows a fourth
group and `namespace_and_ids_are_consistent` covers them; `register_slice3b` calls each `register`; `forget_all` calls
the cutter's recipe cache reset. Then `cargo test`, `cargo sunrise-mod check`, and `PARITY.md`: the eleven rows to
`untested`, plus new rows (§9) for the deliberate differences.

## 9. In-game tests (`eae3b-ingame`: `tests/addons/extendedae/ingame.sh`)

Slice 1 fixture (`me_network 24 100 0`), `me_insert`/`me_count`/`eae_count`/`eae_open_up`, a free row at
`z = 22..30`, the network stocked with 64 each of iron, gold and diamond blocks, certus quartz blocks, redstone,
silicon, sticks and planks, and a creative energy cell.

1. **Ex drive.** Place `extendedae:ex_drive`; `c menu` names `extendedae:ex_drive`. Put a 1k cell in slot 0 and in
   slot 19; `me_insert` 2 types and both cells hold data; priority tab opens. `data get block` `cells` has 20
   entries; a pixel check sees a lit cell on the back face. Hopper above inserts a cell into the first free slot.
2. **Drive upgrade.** A plain `ae2:drive` with cells in 0 and 9; sneak-use `drive_upgrade` in survival → block is
   `ex_drive`, cells 0 and 9 kept, item count −1; unsneaked use opens the drive and does nothing else.
3. **Ex IO port.** Five speed cards; a 64k cell holding 2,000,000 cobblestone empties in ≤ 2 ticks of work (AE2's
   would take > 900); the 5-card panel and redstone card slot accept; fullness "empty" moves the cell out.
4. **Ex molecular assembler.** Beside a provider with a stick pattern, request 32 sticks: `me_count` rises by 32 with
   up to 8 jobs in flight (`c menu` pages 1..8 show grids); with 5 cards each craft takes 1 tick.
5. **Ex inscriber.** Four logic-processor jobs at once (gold + logic press per thread); after ≤ 120 ticks four
   printed logic processors; separate sides on: a hopper below pulls only outputs; stack 64 takes 64 into a slot.
6. **Ex charger.** Four certus crystals by use; after enough ticks all four are charged; a crank on its side turns
   (internal power rises up to 3,200) and not on its front.
7. **Crystal fixer.** `ae2:quartz_block` in front, fuel charged crystals, back on the cable: the block becomes
   damaged → chipped → flawed budding quartz and stops; front `flawless` untouched; plain crystal refused as fuel.
8. **Caner.** A processing pattern water 1000 + `minecraft:bucket` → `minecraft:water_bucket` on a provider beside
   a caner in FILL: requesting a water bucket yields one; EMPTY mode with the inverse pattern returns water and a
   bucket to the network.
9. **Circuit cutter.** Gold block + 100 mB water → 9 printed logic processors after 200 progress (≤ 100 ticks at 0
   cards); auto export pushes into a chest; a cutter neighbour is skipped.
10. **Ingredient buffer.** A provider pushes a processing pattern's iron + 1000 mB lava into it; `data get block`
    `buffer` shows both in separate slots; breaking it drops the iron (fluid lost as upstream `addDrops`).
11. **Persistence.** After `kit_relaunch`: drive cells, IO port cards, assembler cards, inscriber jobs/settings,
    charger items and buffer, fixer progress, caner mode/target, cutter tank/progress, buffer slots.
12. **Recipes.** `skip` (no recipe-craft command), as Slices 2 and 3a.

## 10. Findings (recorded, not acted on unless a lane owns it)

- **F-15** The brief's "4× parallel / 8× speed" assembler is **8 threads at 2× AE2's speed each**
  (`TileExMolecularAssembler.MAX_THREAD = 8`; `CraftingThread.tick` bonuses double AE2's).
- **F-16** `ingredient_buffer` is 36 **generic** slots, not 36 items + 4 tanks, and has **no grid node**.
- **F-17** `caner` never reads ME storage: it is a crafting-machine target (FILL/EMPTY of one container per push).
- **F-18** `crystal_fixer` burns **charged** certus quartz and stops at flawed budding quartz (never flawless).
- **F-19** `cutter/silicon` waits for `silicon_block` (3e); `cutter/accumulation` (MEGA Cells) never ships.
- **F-20** Upstream's ex charger refills inside the per-slot loop (up to 4 × 800 AE a run); ported as is.
- **F-21** Sunrise's assembler is virtual (outputs go straight to the CPU, `autocraft.rs:1053-1057`), so the ex
  assembler inherits that; upstream's per-thread `pushOut` to neighbours and its `SAssemblerAnimation` are not
  reproduced beyond the existing assembler look. PARITY `deliberate difference` row.
- **F-22** Upstream exposes no item handler on the buffer (`GENERIC_INTERNAL_INV` + `FLUID_HANDLER` only); Sunrise
  providers push through `ITEMS`, so the port adds one (D-4), which also lets hoppers in.
- **F-23** Ex IO port at 5 cards moves up to 1,048,576 items a tick; each still pays AE2's per-item power
  (`storage::pay_moved`). Measure tick time in `eae3b-ingame` step 3.
- **F-24** Wrench dismantling of the new blocks stays engine-blocked (PARITY F-2, `src/wrench.rs:191`, `:437`).
- **F-25** The ex inscriber's and ex assembler's page is per screen on the client (as Slice 1's interface pages),
  not the menu's `@GuiSync` page. PARITY `deliberate difference` (D-5).

## 11. Open decisions (recommended option first)

- **D-1 Seam shape.** (a) Core variants for drive, IO port and assembler (they extend AE2's own logic), read-only
  `api::machines` + crank + `CraftingMachine` for the six self-contained machines (§4). (b) Core variants for the
  inscriber and charger too (`HostKind::Inscriber { threads }`, `Charger { slots, buffer }`): no recipe API, but
  ExtendedAE's threads, paging and renders move into `inscriber.rs`/`world.rs`/`effects.rs`. (c) Everything
  self-contained, with an `open_cell` API for the drive/IO port: the addon would re-implement cell mounting and
  priority, which are grid storage — rejected.
- **D-2 Slice size.** (a) All ten ids in 3b, one seam lane. (b) 3b-1 without `ex_molecular_assembler` and `caner`,
  3b-2 with them: both of their seams live in `autocraft.rs` (assembler re-keying at 12 sites, `CraftingMachine` at
  the push), the crafting engine's hottest file; splitting isolates that review but needs a second seam pass.
- **D-3 Caner contract.** (a) `CraftingMachine` seam: upstream's pattern checks, target and eject side exactly.
  (b) Capabilities only: the provider inserts the container and fluid; the caner guesses "done" (container full /
  empty) and ejects to any neighbour — a deliberate difference with wrong-target risk.
- **D-4 Buffer item access.** (a) `ITEMS` + `FLUIDS` handlers over the 36 generic slots (providers can push items;
  hoppers can too). (b) `FLUIDS` only, as upstream's Forge capabilities: providers could not push items in Sunrise,
  so the buffer would hold fluids only.
- **D-5 Page state.** (a) Client-side page for the ex assembler and ex inscriber screens (no menu sync, as Slice 1's
  interface). (b) A server-synced page (needs a menu data slot per screen and a page button id).
- **D-6 New module.** (a) `api::machines` as its own module (one line in the frozen `src/api/mod.rs`, by this
  amendment). (b) Fold the seven functions into `api::hosts` (no `mod.rs` change, a less coherent module).
