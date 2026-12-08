# ExtendedAE — Slice 3c Spec (`eae3c`): Assembler Matrix Multiblock

This spec covers Slice 3c of the port of GlodBlock's **ExtendedAE** (`1.20.1-forge` @ `35d6c10`, version
`1.20-1.4.22-forge`, LGPL-3.0), the same upstream commit as Slices 1 to 3b. Slice 3c adds the six blocks that
`PARITY.md` lists as "Slice 3c" and `eae3.md` §7 names: `assembler_matrix_frame`, `assembler_matrix_wall`,
`assembler_matrix_glass`, `assembler_matrix_pattern` (Pattern Core), `assembler_matrix_crafter` (Craft Core) and
`assembler_matrix_speed` (Speed Core).

Plan node `eae3c-spec`. Base: `int/eae3b` @ `53e67fd` (Slice 3b integrated, API 1.4). All `file:line` references
are to that commit. Upstream paths are under `src/main/java/com/glodblock/github/extendedae/` unless they start with
`assets/` (under `src/main/resources/`).

## 0. Scope and verdict

One multiblock, six ids, all in 3c. Upstream builds it on three AE2 mechanisms at once, and each is core-only in
Sunrise:

| Upstream mechanism | Where it lives in Sunrise | Port |
|---|---|---|
| `IAEMultiBlock` + `MBCalculator` cluster, `GridFlags.MULTIBLOCK` (one channel for the whole matrix), no grid sides until formed | `net.rs` grid walk (`links`/`side_closed`, `:1067`), the multiblock channel pass (`:1324-1350`), the looks pass (`:1700-1716`) | **Core**: a matrix registry (roles + a shape rule from the addon), formation and channel in `net.rs` |
| Each Pattern Core is an `ICraftingProvider` (36 slots, crafting-type patterns only) | `autocraft::scan_patterns` reads only `is_provider` blocks (`autocraft.rs:574-605`) | **Core**: pattern cores join the pattern scan as providers with no neighbours |
| Each Craft Core runs 8 `CraftingMatrixThread`s fed by `ClusterAssemblerMatrix.pushCraftingJob` | The virtual assembler (`AsmKey = (Loc, u8)`, `autocraft.rs:127`; `free_assembler` `:673-681`; push `:897-919`), already 8-thread since 3b | **Core**: a pattern core's free "assembler" is any free thread of any Craft Core in its matrix; Speed Cores set the pace |
| `ContainerAssemblerMatrix` + `GuiAssemblerMatrix` (all pattern cores' slots, search, running jobs, cancel, show-in-terminal) | Menus that reach many blocks' slots are served by core streams (`access_term.rs` is the model) | **Core** server stream and clicks (`src/matrix.rs`), **addon** screen |
| Blocks, models, textures, recipes, the cuboid rule itself | — | **Addon** (`src/addons/extendedae/matrix*/**`, `assets/extendedae/**`, `data/extendedae/**`) |

No SDK gap blocks any id. The one visual that cannot be reproduced is the glass's connected-texture baked model
(F-29, D-9).

## 1. Verified upstream facts

Read at `35d6c10`: `common/me/matrix/{CalculatorAssemblerMatrix, ClusterAssemblerMatrix}.java`,
`common/me/{CraftingThread, CraftingMatrixThread}.java`, `common/tileentities/matrix/TileAssemblerMatrix{Base, Function,
Frame, Wall, Glass, Pattern, Crafter, Speed}.java`, `common/blocks/matrix/BlockAssemblerMatrix{Base, Frame, Glass}.java`,
`container/ContainerAssemblerMatrix.java`, `client/gui/GuiAssemblerMatrix.java`, `client/model/AssemblerGlassBakedModel.java`,
`config/EPPConfig.java`, `common/EPPItemAndBlock.java:127-258`, `common/EAERegistryHandler.java:149`,
`datagen/EPPRecipeProvider.java:465-530`, `assets/ae2/screens/assembler_matrix.json`,
`assets/expatternprovider/{blockstates,models,textures/block/assembler_matrix,lang/en_us.json,ae2guide/epp_intro/assembler_matrix.md}`.

### 1.1 The structure (`CalculatorAssemblerMatrix`)

- **Bounds.** `checkMultiblockScale` (`:25-42`): on each axis `max - min` is at least `MIN_SIZE = 2` and at most
  `EPPConfig.assemblerMatrixSize`, i.e. every edge is **3 to 7 blocks** at the default
  (`device.assembler_matrix_max_size`, default 6, range 3..16; `config/EPPConfig.java:79-81`). Not necessarily a cube.
- **Full.** `verifyInternalStructure` (`:50-79`) visits every position of the box; any position without a matrix
  block entity fails (no hollows).
- **Placement by position** (`:64-75`): strictly inside the box (`isInternal`) → a **function block**
  (`TileAssemblerMatrixFunction`: pattern, crafter or speed core); on one of the 12 box edges (`isEdge`: two
  coordinates on the box's min/max) → **frame**; otherwise (a face) → **wall** (`TileAssemblerMatrixGlass extends
  TileAssemblerMatrixWall`, so glass counts as wall).
- **At least one pattern core and one crafter core** (`:78`). Both can only be interior, so a 3×3×3 box (one
  interior block) **can never form**; the smallest working matrix is 3×3×4 (F-26).
- Formation is AE2's `MBCalculator`: recalculated on `onReady` and on any neighbour change
  (`BlockAssemblerMatrixBase.neighborChanged` → `updateMultiBlock`); breaking any block (`onRemove`) breaks the cluster.

### 1.2 Blocks and cores

| Id | Upstream TE | Grid node | Role in the cluster |
|---|---|---|---|
| `assembler_matrix_frame` | `TileAssemblerMatrixFrame` | `MULTIBLOCK`, `REQUIRE_CHANNEL`, idle **0.5** AE/t (`TileAssemblerMatrixBase.java:54-55`) | Edges. Blockstate `shape` ∈ {`block`, `column_x`, `column_y`, `column_z`} from frame neighbours on both sides of exactly one axis (`BlockAssemblerMatrixFrame.getShapeType`), plus `formed`, `powered` |
| `assembler_matrix_wall` | `TileAssemblerMatrixWall` | as frame, 0.5 | Faces |
| `assembler_matrix_glass` | `TileAssemblerMatrixGlass extends …Wall` | as frame, 0.5 | Faces; `glassProps().noOcclusion()`, skylight passes, shade 1; connected-texture model (`AssemblerGlassBakedModel`: 26-neighbour mask, `glass/face_{a,b,c}`, `glass/sides`, cutout) |
| `assembler_matrix_pattern` | `TileAssemblerMatrixPattern` (`ICraftingProvider`, `PatternContainer`) | as frame, idle **1** (`TileAssemblerMatrixFunction.java:12`) | `INV_SIZE = 36` pattern slots (`:38`), max stack 1. Filter: an encoded pattern that decodes to `IMolecularAssemblerSupportedPattern` (crafting, smithing table, stonecutting; **no processing**) (`:155-165`). `pushPattern` → `cluster.pushCraftingJob`; `isBusy` = no crafter has a free thread (`:131-132`). Terminal group: icon/name = the pattern core item, tooltip `gui.expatternprovider.assembler_matrix.pattern` ("Only accepts crafting pattern") (`:151-154`). Visible-in-terminal = `Settings.PATTERN_ACCESS_TERMINAL` (default YES). NBT `pattern` |
| `assembler_matrix_crafter` | `TileAssemblerMatrixCrafter` | idle 1, `IGridTickable` | `MAX_THREAD = 8` (`:38`) `CraftingMatrixThread`s. A job goes to the first thread that takes it. Outputs go to an output buffer flushed into **ME storage** each tick (`:117`, `:205`); buffer over `MAX_BUFF = 128` items → crafter reports all 8 threads used, flush failures cool down `COOL_TIME = 100` ticks. NBT `#ct0..#ct7`, `inv`, `buffer` |
| `assembler_matrix_speed` | `TileAssemblerMatrixSpeed` | idle 1 | `cluster.addSpeedCore()`, capped at **5** (`ClusterAssemblerMatrix.java:60`) |

Every block: `metalProps()` (glass: `glassProps()`), blockstate `formed` and `powered` (`BlockAssemblerMatrixBase`),
grid sides **all six when formed, none when not** (`TileAssemblerMatrixBase.getGridConnectableSides`, `:224-230`).
The whole matrix uses **one channel** (`MULTIBLOCK` + `IGridMultiblock` service over all members). `powered` =
`getMainNode().isOnline()`. Every block exposes `ITEM_HANDLER` (any side) = an insert-only combined inventory over
all pattern cores' slots, or nothing when unformed (`:250-258`, `getPatternInv`). Use opens the GUI only when formed
and active (`BlockAssemblerMatrixBase.openGui`, `:75-79`); unformed passes.

### 1.3 Crafting pace (`CraftingThread.tick`, `:150-165`)

A thread's progress a tick by speed cores `c` (0..=5): `+userPower(t, bonus, tax)` with `(bonus, tax)` =
`(20,1.0) (26,1.3) (34,1.7) (40,2.0) (50,2.5) (100,5.0)` — exactly **2× AE2's per-tick bonus** `[10,13,17,20,25,50]`
with AE2's tax; a craft completes at 100; AE a tick `bonus × tax` (capped 5000, `:239`). So in Sunrise terms the
matrix is `cards = min(speed_cores, 5)`, `speed = 2`, the same as 3b's ex assembler (`eae3b.md` §3.2):

| Speed cores | 0 | 1 | 2 | 3 | 4 | ≥5 |
|---|---|---|---|---|---|---|
| Ticks a craft (`asm_ticks(c, 2)`, `autocraft.rs:105-110`) | 5 | 4 | 3 | 3 | 2 | 1 |
| AE a craft (`asm_ae(c, 2)`, `:112-115`) | 100 | 135.2 | 173.4 | 240 | 250 | 500 |

Checked against upstream per tick: c=1 → 26/tick, 4 ticks, 4 × 33.8 = 135.2; c=5 → 100 in 1 tick for 500.

`CraftingMatrixThread` (non-substitute crafting patterns) caches the assembled result per pattern in a 100-entry LRU;
it changes speed only, not results.

### 1.4 Menu and screen (`ContainerAssemblerMatrix`, `GuiAssemblerMatrix`, `assets/ae2/screens/assembler_matrix.json`)

- Menu `assembler_matrix` (registered under `ae2:` upstream, `EAERegistryHandler.java:149`), opened from **any**
  formed, active block of the matrix.
- No real machine slots: per pattern core (`PatternSlotTracker`, keyed by `getLocateID() = pos.asLong()`) its 36
  slots are streamed (`SAssemblerMatrixUpdate`, full then diffs) and clicked through `InventoryActionPacket`
  (`PICKUP_OR_SET_DOWN`, `SPLIT_OR_PLACE_SINGLE`, `SHIFT_CLICK`, `MOVE_REGION`, `CREATIVE_DUPLICATE`), every insert
  through the pattern filter. Shift-click from the player inventory puts a pattern into the first empty core slot.
- Synced values: `running_update` = busy threads over all crafters (`getBusyCrafterAmount`), `pattern_mode_update`
  = the show-in-terminal setting.
- Actions: `cancel` → every crafter `stop()`s (threads drop their plans, held grid items go to the buffer, buffer
  flushes to ME storage); `pattern_mode` → `broadcastConfig(PATTERN_ACCESS_TERMINAL, YES|NO)` to every block.
- Screen: background `guis/assembler_matrix.png` src `(0,0,195,199)` (256×256 file); title
  `gui.expatternprovider.assembler_matrix` at (7,6); player inventory title at (7, bottom 93); inventory at (8, bottom
  82), hotbar (8, bottom 24); scrollbar at (175,31), height `4 × 18 − 2`, range `rows − 4`, step 2; search field
  (7,17) 65×10, tooltip `gui.expatternprovider.assembler_matrix.tooltip` ("Search pattern"), right-click clears it,
  matches filled `0x8A00FF00`, others `0x6A000000`; 4 visible rows of 9 slots at `x = 8 + col × 18`,
  `y = (i + 1) × 18 + 13`; when fewer than 4 rows, empty-row sprites `(0,199)`, `(0,217)`, `(0,235)` 162×18 at
  `(7, 18 × row + 30)` (first, middle, last); "Running Jobs: %s"
  (`gui.expatternprovider.assembler_matrix.threads`) at (80,19); left toolbar: cancel (`Icon.CLEAR`, tooltip
  `gui.expatternprovider.assembler_matrix.cancel` "Stop all crafting jobs and return ingredients") and the
  pattern-access show/hide toggle (`Icon.PATTERN_ACCESS_SHOW/HIDE`, AE2's `PatternAccessTerminalHint`).

### 1.5 Recipes (`datagen/EPPRecipeProvider.java:465-530`)

| Recipe | Out | Shape | Keys |
|---|---|---|---|
| `assembler_matrix_frame` (`:466-475`) | 1 | `BIB` / `IGI` / `BIB` | B lapis lazuli, I iron ingot (tag), G `ae2:quartz_glass` |
| `assembler_matrix_wall` (`:477-486`) | 1 | `BIB` / `IGI` / `BIB` | B smart cable (tag), I nether quartz (tag; upstream `ConventionTags.NETHER_QUARTZ`), G logic processor |
| `assembler_matrix_glass` (`:488-497`) | 2 | `BIB` / `IGI` / `BIB` | B smart cable (tag), I `ae2:quartz_glass`, G logic processor |
| `assembler_matrix_speed` (`:499-508`) | 2 | `BIB` / `BGB` / `BIB` | B red lumen paint ball, I speed card, G `assembler_matrix_wall` |
| `assembler_matrix_crafter` (`:510-519`) | 2 | `BIB` / `BGB` / `BIB` | B purple lumen paint ball, I `ex_molecular_assembler`, G `assembler_matrix_wall` |
| `assembler_matrix_pattern` (`:521-530`) | 2 | `BIB` / `BGB` / `BIB` | B blue lumen paint ball, I `#expatternprovider:extended_pattern_provider` (`util/EPPTags.java:13`; F-39), G `assembler_matrix_wall` |

### 1.6 Assets and names

- Blockstates: frame multipart over `shape` × `powered` → `assembler_matrix/frame_{block,column}_{on,off}` (columns
  turned `x:90,y:90` / none / `x:90` for x / y / z); wall, pattern, crafter, speed single variant (`cube_all` on
  `wall_block`, `pattern_core`, `crafter_core`, `speed_core`); glass → custom loader `expatternprovider:assembler_matrix_glass`.
- Textures `textures/block/assembler_matrix/{crafter_core, frame_block_off, frame_block_on, frame_column_off,
  frame_column_on, pattern_core, speed_core, wall_block}.png`, `glass/{face_a, face_b, face_c, full, sides}.png`;
  glass item model `cube_all` on `glass/full`. GUI `assets/ae2/textures/guis/assembler_matrix.png`.
- Lang: `block.expatternprovider.assembler_matrix_{frame,wall,glass}` "Assembler Matrix Frame/Wall/Glass",
  `…_pattern` "Assembler Matrix Pattern Core", `…_crafter` "Assembler Matrix Craft Core", `…_speed` "Assembler
  Matrix Speed Core"; `gui.expatternprovider.assembler_matrix{,.tooltip,.pattern,.threads,.cancel}` (above).
- Loot: every ExtendedAE block drops itself (`EPPLootTableProvider.java:31`); the pattern core also drops its
  patterns, the crafter its held grid items and buffer (`addAdditionalDrops`).

## 2. Hard rules (all lanes)

Slices 1–3b rules (`eae1.md` §1, `eae2.md` §1, `eae3.md` §2, `eae3b.md` §2) apply: the path boundary
(`crate::api::…` / `crate::addons::…` / `mod_api` only in `src/addons/**`), `src/addons/extendedae/mod.rs` edited
only by `eae3c-integrate`, `src/api/**` edited only by `eae3c-seam`, panics on registration errors, upstream pixels
byte for byte. In addition:

1. **Nothing registered means AE2 is unchanged.** Every new hook answers "not a matrix block" with an empty registry;
   each core lane proves it with a unit test (AE2's grid walk, channel count, pattern scan, assembler pushes and
   access terminal unchanged).
2. **One cluster truth.** Formation is computed once per grid rebuild in `net.rs` and read by everyone else through
   `net::matrix_of` (§3.3). No other lane flood-fills matrix blocks.
3. **Ids.** Block ids under `extendedae:` (`PARITY.md` Integration row), paths as upstream; menu
   `extendedae:assembler_matrix`; GUI sprite `extendedae:gui/assembler_matrix`.

## 3. Core seam check (measured at `53e67fd`)

### 3.1 What exists and what it lacks

| Need | Existing mechanism | Gap |
|---|---|---|
| Multiblock blocks as grid devices | `register_cpu_block` + `CpuRole` + `ClusterRule` (`src/api/hosts.rs:700-740`), read by `net::is_crafting` (`net.rs:268-271`), `crafting_clusters` (`:1134-1181`) and `autocraft::refresh_cpus` (`:1011-1060`) | Those blocks **are crafting CPUs** (`is_crafting` → CPU status screen, CPU storage/threads). The matrix is not a CPU; reusing `CpuRole` would make it one |
| One channel per multiblock | `graph.set_multiblock` in the `rb.cpus` pass (`net.rs:1324-1350`), counted once by `channels_wanted` (`grid.rs:465-473`) and `try_use_channel` (`grid.rs:479-484`) | `wanted` is `is_crafting || spatial_pylon` only |
| No sides until formed | `side_closed` (`net.rs:1067`) | No formed check for addon blocks |
| A device block per id | `devices::register_device_blocks` (`devices.rs:97-125`), `is_device` (`net.rs:48-50`, `DEVICES` by `ae2_name`), `node_kind` (`net.rs:275-…`) | Addon ids have no `ae2_name`; they must be told apart by registry, as `cpu_role` is |
| Device nodes reported by the addon (`api::device::report_device_node`, `src/api/device.rs:56`) | — | Each node needs its own channel and "carries no channels through itself" (`device.rs` module doc): a 7×7×7 matrix would ask 343 channels. Not a fit (D-7 b) |
| Patterns from a non-provider block | `scan_patterns` (`autocraft.rs:574-605`) over `is_provider` (`:85-87`) with `provider_slots` | Pattern cores are not providers (no return slots, no blocking/lock/priority, no neighbours) |
| Crafts on several threads | 3b's `AsmKey = (Loc, u8)` (`autocraft.rs:127`), `first_free_thread` (`:668-670`, caps at 8), `free_assembler` (`:673-681`), push (`:897-919`, pace from `speed_cards` `:130-133` and `assembler_spec`) | `free_assembler` looks only at the provider's six neighbours; pace only from card slots |
| A menu over many blocks' pattern slots | `access_term.rs` (`view` `:164-218`, `button` `:220-262`, pure `slot_action` `:84-115`, `slot_button` `:39-42`), served from `autocraft::send_screens` (`:1971-2000`) and `menu_button` (`:2191-2220`) | Bound to terminal viewers and `is_provider` |
| Listing in the pattern access terminal | `access_term::view` lists `is_provider` devices (`:173`), slots `provider_slots` (`:187`), hide flag NBT `pat_hide` (`:185`), group from neighbours (`machines`, `:132-155`) | Pattern cores missing |

Verdict: the matrix is a **core multiblock kind** with an addon-supplied shape rule — the same split as the quantum
computer's `ClusterRule` (shape in the addon, cluster mechanics in core), but its own registry so it never becomes a
CPU. The virtual assembler 3b built is reused unchanged in shape: Craft Core `q` with thread `t` is `AsmKey ((dim, q), t)`.

### 3.2 Seam amendment (API 1.5): lane `eae3c-seam` (serial, lands first)

**Owns:** `src/api/hosts.rs`, `src/api/menu.rs`, `src/api/mod.rs` (only `API_VERSION` → `(1, 5)`), `docs/addon-api.md`
(new §13 "Amendment eae3c (API 1.5)"), the new **`src/matrix.rs` skeleton** (types, constants, client view store,
stubs), `src/lib.rs` (only `mod matrix;`), and two **stubs** filled by later lanes: `net::matrix_of` (returns `None`)
and `autocraft::{matrix_running, matrix_cancel}` (0 / no-op). With nothing registered no behaviour changes;
`cargo test` stays green.

#### `src/api/hosts.rs`

```rust
/// What a block is to an assembler matrix (ExtendedAE's TileAssemblerMatrix* roles).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub enum MatrixRole {
    /// Frame, wall or glass: shape only (which one goes where is the rule's business).
    Casing,
    /// A pattern core: `slots` pattern slots of crafting-type patterns (TileAssemblerMatrixPattern.INV_SIZE).
    Pattern { slots: usize },
    /// A craft core: `threads` crafting jobs at once (TileAssemblerMatrixCrafter.MAX_THREAD).
    Crafter { threads: usize },
    /// A speed core: counted by the rule's `pace`.
    Speed,
}

/// The shape and pace of an assembler matrix (CalculatorAssemblerMatrix, ClusterAssemblerMatrix.addSpeedCore).
pub trait MatrixRule: Send + Sync {
    /// Whether `block` is one of this rule's blocks.
    fn owns(&self, block: &str) -> bool;
    /// Whether these face-connected blocks (all owned) form a working matrix.
    fn valid(&self, blocks: &[(Pos, &str)]) -> bool;
    /// The longest edge a matrix may have; the flood fill gives up past it (ExtendedAE: 7).
    fn max_edge(&self) -> i32;
    /// AE2 acceleration cards (0..=5) and pace multiplier for `speed_cores` speed cores (ExtendedAE: (min(n,5), 2)).
    fn pace(&self, speed_cores: usize) -> (usize, u32);
    /// The menu every formed block opens.
    fn menu(&self) -> &'static str;
}

/// Makes `block` a matrix block with `role`, drawing `idle_power` AE a tick (AE2's block entity Part on the addon's
/// type; a pattern core also gets its slots). Refused: an empty or `ae2:` id, an id already a host or CPU block,
/// `Pattern { slots }` outside 1..=36, `Crafter { threads }` outside 1..=8, an idle power not finite and >= 0, a
/// second different role. The same call again is Ok.
pub fn register_matrix_block(r: &mut dyn Registrar, block: &'static str, role: MatrixRole, idle_power: f64) -> Result<(), ApiError>;

/// Adds a matrix rule and registers its menu. Refused: `max_edge` outside 3..=17; a `pace(n)` for n in 0..=4096
/// with cards > 5 or speed outside 1..=8 (probed once here); a second rule owning a block another rule owns.
pub fn register_matrix_rule(r: &mut dyn Registrar, rule: &'static dyn MatrixRule) -> Result<(), ApiError>;

// In-fork hooks (pub(crate)), empty registry = "not a matrix":
pub(crate) fn matrix_role(block: &str) -> Option<(MatrixRole, f64)>;
pub(crate) fn matrix_rule(block: &str) -> Option<&'static dyn MatrixRule>;
```

`register_matrix_block` records first, then `devices::register_device_blocks(r, path, &[block])` and
`crate::declare_storage_for(r, block)` (as `register_cpu_block`, `hosts.rs:722-729`). Mirrors to name in the doc
comment: `appeng.me.cluster.IAEMultiBlock`, `appeng.me.cluster.MBCalculator`, `appeng.api.networking.GridFlags.MULTIBLOCK`,
`appeng.api.networking.crafting.ICraftingProvider`.

#### `src/api/menu.rs`

```rust
/// The open assembler matrix as the server last streamed it (ContainerAssemblerMatrix): each pattern core's slots
/// (ordered by position), the busy threads over all craft cores, and whether its cores show in pattern access terminals.
pub struct MatrixView { pub cores: Vec<PatternProviderView>, pub running: usize, pub shown: bool }
pub fn client_matrix_view() -> Option<MatrixView>;
/// A pattern core slot click: core index in `MatrixView::cores`, slot 0..36.
pub fn matrix_slot_button(core: usize, slot: usize, click: PatternClick) -> i32;
pub const MATRIX_CANCEL: i32 = crate::matrix::BTN_CANCEL;   // "cancel"
pub const MATRIX_SHOW: i32 = crate::matrix::BTN_SHOW;       // "pattern_mode" toggle
```

`PatternProviderView` and `PatternClick` are 1.2's (`menu.rs:178-210`); a core's `group` is its block id.

#### `src/matrix.rs` skeleton (seam), filled by `eae3c-core-matrix`

```rust
/// A formed matrix, as `net` worked it out at the last rebuild.
pub(crate) struct Matrix {
    pub(crate) min: Pos, pub(crate) max: Pos,
    pub(crate) members: Vec<Pos>,             // sorted
    pub(crate) patterns: Vec<(Pos, usize)>,   // pattern cores and their slots, sorted by position
    pub(crate) crafters: Vec<(Pos, usize)>,   // craft cores and their threads, sorted by position
    pub(crate) speed_cores: usize,            // raw count (the rule caps it)
    pub(crate) rule: &'static dyn crate::api::hosts::MatrixRule,
}
impl Matrix { pub(crate) fn pace(&self) -> (usize, u32) { self.rule.pace(self.speed_cores) } }

pub(crate) const NET_MTX: &str = "ae2:mtx";
pub(crate) const BTN_CANCEL: i32 = crate::autocraft::ENC | 70;   // free at 53e67fd (highest `ENC | n` is 64)
pub(crate) const BTN_SHOW: i32 = crate::autocraft::ENC | 71;
pub(crate) const MTX_SLOT: i32 = crate::autocraft::ENC | (1 << 24);   // + (core << 8 | slot << 2 | click)
/// Crafting-type pattern items (IMolecularAssemblerSupportedPattern): not processing, not a processing extension.
pub(crate) fn assembler_pattern(item: &str) -> bool;
// Stubs (filled by eae3c-core-matrix): container_of, items (capability), view, button, player_tick, from_server,
// client_view.
```

#### Seam unit tests

Empty registry: `matrix_role("ae2:crafting_unit") == None`, `matrix_rule(..) == None`, `matrix_of` is `None`.
`register_matrix_block` refuses `ae2:` and empty ids, `Pattern { slots: 0 | 37 }`, `Crafter { threads: 0 | 9 }`, a
NaN or negative idle, a role change, an id already registered with `register_cpu_block`; accepts the six §5.2 specs
twice. `register_matrix_rule` refuses `max_edge` 2 and 18 and a rule whose `pace(6)` returns 6 cards. `matrix_slot_button`
round-trips (core 124, slot 35, Duplicate). `assembler_pattern`: crafting, smithing table, stonecutting true;
processing and a registered processing extension false.

### 3.3 Core lanes (parallel after `eae3c-seam`; disjoint files)

#### `eae3c-core-net` — `src/net.rs` only

- `is_device` (`net.rs:48-50`): `|| crate::api::hosts::matrix_role(block).is_some()`.
- `node_kind` (`net.rs:275`): a matrix block is `NodeKind::device(idle)` (requires a channel, carries 8).
- **Formation** `fn matrix_at(host, level, p) -> Option<Arc<Matrix>>`: from `p`, flood-fill face neighbours whose
  `block_id` has a `matrix_role` and the same `matrix_rule` (stop and fail when the box exceeds `max_edge()` on any
  axis), then `rule.valid(&members)`. Memoised for the rebuild (cleared with `links_cache`, `net.rs:1192-1193`), one
  fill per component. Fills `patterns`/`crafters`/`speed_cores` from roles.
- `side_closed` (`net.rs:1067`): a matrix block with no formed matrix is closed on all six sides (upstream: no grid
  sides until formed); formed, it is open on all six (cables touch any face, members join each other).
- Multiblock channel (`net.rs:1324-1350`): the `wanted` grouping gains a third kind (CPU / pylon / **matrix**); each
  formed matrix's members get one `set_multiblock` group, so the whole matrix takes **one** channel. Never merged with
  an adjacent CPU or pylon.
- `LevelNet` gains `matrices: HashMap<Pos, Arc<Matrix>>` (every member → its matrix), set at the end of `rebuild`
  (also on the cached path); `pub(crate) fn matrix_of(dim, pos) -> Option<Arc<Matrix>>` replaces the stub.
- Looks (`net.rs:1700-1716`): each matrix block gets `formed` (`true`/`false`) and `powered` (`device_state(..).1`,
  upstream `isOnline`), flags 3, only on change.
- Tests (fake rule: full cuboid, edges `t:frame`, faces `t:wall`, interior cores, ≥1 pattern and crafter):
  3×3×4 forms (36 members, 1 pattern, 1 crafter); 3×3×3 never forms; a hollow box fails; an 8-long box fails
  without visiting more than `max_edge + 1` along that axis; unformed blocks join no cable; a formed matrix beside a
  controller wants **one** channel (`channels_wanted`); an empty registry leaves `crafting_clusters` and a CPU's
  channel count unchanged.

#### `eae3c-core-autocraft` — `src/autocraft.rs` only

- `scan_patterns` (`:574-605`): also each active device with `matrix_role == Pattern { slots }` and `matrix_of` Some:
  slots `0..slots` decoded; a processing pattern is skipped (the slot filter keeps them out; a hand-edited NBT
  cannot sneak one in). Its `Loc` is the core's position.
- `CpuNet::refresh` (`:750-780`): for a pattern core, `craft_free` = its matrix has a free thread; `proc_free =
  false`; lock/blocking/priority read from its NBT as today (none set → 0, upstream has none).
- `free_assembler` (`:673-681`): for a pattern core, the first `(q, t)` over `matrix.crafters` (sorted) with
  `t < threads` and not busy, via `first_free_thread`; for anything else unchanged.
- `push_pattern` crafting branch (`:897-919`): for a pattern core, `(cards, speed) = matrix.pace()` instead of
  `speed_cards(asm)` / `assembler_spec(block).1`; power is drawn at the core's grid as today
  (`net::extract_power(pd, at, asm_ae(cards, speed))`); the `Asm` key is `((pd, crafter), t)`.
- `send_screens` (`:1971-2000`): `else if matrix_role(&block).is_some() { (NET_MTX, crate::matrix::view(host, level,
  dim, player, pos)) }`.
- `menu_button` (`:2191-2220`): `_ if matrix_role(block).is_some() => crate::matrix::button(host, player, pos, id,
  fields, carried)`.
- Fill the seam stubs: `pub(crate) fn matrix_running(dim, crafters: &[Pos]) -> usize` (count of `assembling` keys at
  those positions) and `pub(crate) fn matrix_cancel(host, dim, at: Pos, crafters: &[Pos])` (remove those `Asm`
  entries; insert each one's grid inputs into the grid storage at `at`, `spill` the rest; the CPU's job then waits,
  as upstream — F-32).
- Tests: pace table §1.3 for 0..=6 speed cores (6 → 5's); 2 craft cores × 8 threads take 16 jobs in one tick and a
  17th waits; a processing pattern in a core is not scanned; `matrix_cancel` returns a 9-plank grid and
  `matrix_running` drops to 0; an empty registry leaves AE2's assembler golden tests (`:3027-3090`) unchanged.

#### `eae3c-core-access` — `src/access_term.rs` only

- `view` (`:164-218`): the list also takes matrix pattern cores on the grid with a formed matrix; slots from the
  role; hidden by their `pat_hide` NBT, as providers; group word = the core's own block id (no machines; tooltip:
  D-10). Sort as providers (`sort_value`).
- `button` (`:220-262`): a target may be a pattern core (`matrix_role == Pattern`, formed, same online grid); its
  slot limit is the role's slots; only `matrix::assembler_pattern` items go in (the `pattern` flag of `slot_action`).
- Tests: a core with 36 slots is listed with group `t:pattern`; `pat_hide` hides it in mode 0 and shows it in mode 2;
  a processing pattern click on a core slot is refused, a crafting one taken; no registry → view text unchanged.

#### `eae3c-core-matrix` — `src/matrix.rs` (body), `src/lib.rs` (dispatch lines only), `src/devices.rs` (matrix arms only)

- `container_of(block)` (called from `lib.rs:214`, before the provider arm `:282`): a pattern core → `slots` slots, no
  faces, no inputs/outputs (hoppers go through the capability below), menu `rule.menu()`; casing/crafter/speed → 0
  slots, menu `rule.menu()`.
- `items` capability (arm in `devices.rs:97-125`, `capdefer::items(capdefer::always, crate::matrix::items)`): on every
  side of a formed block, an insert-only handler over all its matrix's pattern core slots in order, taking only
  `assembler_pattern` items, one to a slot; nothing extracts; unformed → no slots (upstream `getPatternInv`).
- `view(host, level, dim, player, pos)`: `#run <n>` (`autocraft::matrix_running`), `#show <0|1>` (first core's
  `pat_hide` inverted), then per pattern core `@x y z` and its slots (`key` or `-`), the access terminal's line format
  so `PatternProviderView` parsing is shared; `#off` when the block's matrix is gone or not active.
- `button`: `MTX_SLOT` clicks → `access_term::slot_action` on that core's slot (pattern = `assembler_pattern`;
  shift-click into the inventory in `player_tick`, as `access_term`); `BTN_CANCEL` →
  `autocraft::matrix_cancel`; `BTN_SHOW` → toggle `pat_hide` on every pattern core of the matrix (upstream
  broadcasts to all members; only cores are ever listed, F-35). Validated: the viewer's block is in the same matrix,
  the matrix is formed and active.
- Shift-click from the player's inventory into the matrix (upstream `transferStackToMenu`): first empty core slot.
- `devices.rs`: `predict_claims` arm (`:464`): a matrix block claims the use when `formed == "true"` and not
  sneaking; `use_block` (`:501`): a matrix block opens only when its `formed` property is true and its device is
  active (upstream `isActive && isFormed`), else passes.
- `lib.rs`: `container_of` arm, `player_tick` call beside `access_term::player_tick` (`:707`), the client stream
  `NET_MTX` into `matrix::from_server` beside the access terminal's.
- Tests: capability inserts a crafting pattern into core 0 slot 0, refuses a processing pattern and a second item in
  a filled slot, extracts nothing; `view` lines for 2 cores; `BTN_SHOW` flips `pat_hide` on both cores; a click
  from a viewer of another matrix is ignored.

## 4. Addon lanes (parallel after `eae3c-seam`; each owns its directory)

All under `src/addons/extendedae/`. Each exposes `pub(crate) fn register(r, cx)`; id consts stay private until
`eae3c-integrate` swaps them for `crate::addons::extendedae::*`.

| Lane | Owns | Builds | Unit tests |
|---|---|---|---|
| `eae3c-rule` | `matrix_rule/**` | `AssemblerMatrixRule: MatrixRule` — `owns` the six ids; `valid`: bounding box each axis `2 ≤ max−min ≤ 6`, member count = box volume, interior ∈ {pattern, crafter, speed}, the 12 edges = frame, other faces ∈ {wall, glass}, ≥1 pattern and ≥1 crafter (§1.1); `max_edge` 7; `pace(n) = (n.min(5), 2)`; `menu` `extendedae:assembler_matrix`. `register` calls `register_matrix_rule` | 3×3×4 valid; 3×3×3 invalid; 7×7×7 valid, 8×3×3 invalid; a core on a face, a wall on an edge, glass on an edge each invalid; glass on a face valid; no crafter invalid; `pace` 0..=7 |
| `eae3c-blocks` | `matrix/**` | The six blocks (metal properties; glass non-occluding, skylight, shade 1, cutout), block-state properties `formed`, `powered` (all) and `shape` (frame); `register_matrix_block` with `Casing` 0.5 ×3, `Pattern { slots: 36 }`, `Crafter { threads: 8 }`, `Speed` at 1.0 (§1.2); a frame `BlockPart` setting `shape` on `state_for_placement` and `neighbor_changed` (`getShapeType`: both neighbours frames on exactly one axis) | shape for each axis, a corner (`block`), two axes (`block`) |
| `eae3c-screen` | `matrix_screen/**` | `MenuScreen` for `extendedae:assembler_matrix` over `api::menu::client_matrix_view()`: §1.4 layout, rows of 9 per core in core order, search on pattern outputs (`api::menu::pattern_io`) with the two fills, scrollbar, empty-row sprites, "Running Jobs: %s", cancel and show/hide buttons (`MATRIX_CANCEL`, `MATRIX_SHOW`), clicks `matrix_slot_button`, tooltips `api::menu::pattern_tooltip` | row/slot positions (row 0 col 8 at (152,31)); scroll range `max(0, rows−4)`; empty-row sprite pick for 0..3 rows; search match/dim sets; button ids |
| `eae3c-content` | `assets/extendedae/{blockstates,models,textures/block/assembler_matrix}/**` (new files), `assets/extendedae/textures/gui/assembler_matrix.png`, `assets/extendedae/lang/en_us.json` (13 keys), `data/extendedae/{recipe,loot_table}/**` (new files), `data/minecraft/tags/block/mineable/pickaxe.json` (six ids) | §1.6 blockstates and models (frame multipart, cores/wall `cube_all`; **glass `cube_all` on `glass/full`**, D-9) under `extendedae:`, all textures byte for byte, GUI texture from upstream's `ae2` namespace, lang (`gui.expatternprovider.assembler_matrix.*`, the key prefix the existing 58 `gui.` keys keep), self-drop loot, §1.5 recipes (the pattern core's `I` is the item `extendedae:ex_pattern_provider`: no `extended_pattern_provider` tag exists at `53e67fd`, F-39) | JSON parses; every model texture exists; every recipe key resolves; PNG bytes equal upstream |

Cross-lane contracts: menu `extendedae:assembler_matrix`; GUI sprite `extendedae:gui/assembler_matrix` (src
`(0,0,195,199)`, empty rows at `(0,199)`, `(0,217)`, `(0,235)`); block-state properties `formed`, `powered` (written
by `eae3c-core-net`, declared by `eae3c-blocks`), `shape` (frame, `eae3c-blocks`); lang keys
`block.extendedae.assembler_matrix_*`, `gui.expatternprovider.assembler_matrix{,.tooltip,.pattern,.threads,.cancel}` (as Slices 1–3b keep upstream's `gui.` keys).

## 5. Lane order

```
eae3c-seam ──► eae3c-core-net ∥ eae3c-core-autocraft ∥ eae3c-core-access ∥ eae3c-core-matrix
           └─► eae3c-rule ∥ eae3c-blocks ∥ eae3c-screen ∥ eae3c-content
                                   all ──► eae3c-integrate ──► eae3c-ingame
```

Eight lanes after the seam; no file is shared between parallel lanes (`net.rs`, `autocraft.rs`, `access_term.rs`,
`matrix.rs`+`lib.rs`+`devices.rs` arms, and four addon directories plus assets/data). The seam's stubs are the only
cross-file contracts the core lanes compile against: `net::matrix_of`, `matrix::Matrix`, `autocraft::{matrix_running,
matrix_cancel}`, `matrix::{view, button, assembler_pattern}`.

## 6. Integration (`eae3c-integrate`)

`src/addons/extendedae/mod.rs`: the modules (`matrix_rule`, `matrix`, `matrix_screen`); six id consts (documented
"slice 3c"); `SLICE_IDS` grows a fifth group and `namespace_and_ids_are_consistent` covers them; `register_slice3c`
calls the rule's `register` before the blocks' (the rule must own the ids when the first block reports). Then
`cargo test`, `cargo sunrise-mod check`, and `PARITY.md`: the six rows to `untested`, plus `deliberate difference`
rows for F-28 (outputs credited to the CPU), F-29 (glass look) and F-34 (terminal group tooltip, if D-10 a).

## 7. In-game tests (`eae3c-ingame`: `WORLD=AE2TestEAE3C tests/addons/extendedae/ingame.sh`)

Slice 1 fixture (`me_network 24 100 0`), `me_insert`/`me_count`/`eae_count`/`eae_open_up`, a free area at
`x = 30..37, y = 100..106, z = 32..39` fed by one fluix cable from the network, the network stocked with 64 oak
planks and a creative energy cell, a crafting CPU, and a pattern access terminal. New helper `eae_matrix X Y Z DX DY
DZ CORES…` fills a box: edges frame, faces wall (glass on one face), interior from the list.

1. **Does not form.** 3×3×3 with a pattern core inside: every block `formed=false`, `powered=false`, `me_online`
   false, use opens nothing (`c menu` none). 3×3×4 with two crafter cores (no pattern): not formed.
2. **Forms.** 3×3×4 with pattern + crafter: all 36 blocks `formed=true` and `powered=true`; `me_online` true at a
   corner and at the far face; the network's used channels rise by exactly **1**.
3. **Frame shape.** Edge mid-blocks are `column_x/y/z` along their edge; the eight corners `block`.
4. **Menu.** Use a glass block: `c menu` names `extendedae:assembler_matrix`, title "Assembler Matrix", "Running Jobs:
   0", 4 rows of empty core slots drawn (pixel check at slot 0 and slot 35).
5. **Patterns in.** A hopper on the top face with a stick crafting pattern and a processing pattern: the crafting one
   lands in core slot 0 (`data get block` `pattern`), the processing one stays in the hopper. A click in the menu
   places a second crafting pattern in slot 1; shift-click takes it back to the inventory.
6. **Crafting.** Request 64 sticks: `me_count minecraft:stick` rises by 64; while running, "Running Jobs" shows 1..8
   and never more than 8 (one crafter); no speed cores: about 5 ticks a craft.
7. **Speed and threads.** A 5×5×5 matrix: interior 1 pattern, 2 crafters, 24 speed cores. Request 128 sticks: 16
   jobs in flight at once and each craft 1 tick (32 crafts take ≤ 3 ticks of work); grid AE falls by 500 a craft.
8. **Access terminal.** The pattern access terminal lists a group "Assembler Matrix Pattern Core" with 36 slots
   holding the stick pattern; the menu's show/hide button hides it (mode 0) and shows it again.
9. **Cancel.** Start a 256-stick job, press cancel: "Running Jobs" drops to 0 and the planks in the grids come back to
   the network (`me_count` planks back up by the in-flight amount).
10. **Break and re-form.** Break one edge frame: every block `formed=false`, the channel is released, the pattern core
    keeps its patterns; put it back: formed again. Break the pattern core: its patterns drop as items.
11. **Too big.** An 8×3×4 box does not form.
12. **Persistence.** After `kit_relaunch`: formed state, patterns in the core, the hide flag.
13. **Recipes.** `skip` (no recipe-craft command), as Slices 2 to 3b.

## 8. Findings (recorded, not acted on unless a lane owns it)

- **F-26** A 3×3×3 matrix can never form: its one interior block cannot be both the required pattern core and craft
  core (`CalculatorAssemblerMatrix.java:64-78`). The smallest is 3×3×4. Upstream's guide says "edge lengths between
  3 and 7" — true for each edge, not for the cube. Ported as is.
- **F-27** The size cap is a config (`device.assembler_matrix_max_size`, default 6 → longest edge 7, range 3..16 →
  4..17). Sunrise has no ExtendedAE config file (as `exBusMultiplier`, `PARITY.md` Import/Export Bus row): fixed at
  the default (D-12).
- **F-28** Upstream craft cores buffer outputs and flush them into ME storage (jam above 128 items, 100-tick
  cool-down); Sunrise's virtual assembler credits the CPU directly (as 3b's F-21). The jam cannot happen. PARITY
  `deliberate difference`.
- **F-29** The glass's connected-texture `IDynamicBakedModel` (26-neighbour mask) has no Sunrise equivalent; the port
  uses the static `glass/full` model (D-9). PARITY `deliberate difference`.
- **F-30** Pace is 3b's ex assembler table: `cards = min(speed_cores, 5)`, speed 2 (§1.3); speed cores past five do
  nothing (`ClusterAssemblerMatrix.java:60`).
- **F-31** Upstream hands a job to an arbitrary free crafter (a hash set, `getAvailableCrafter`); the port takes the
  lowest-positioned free crafter and thread. Throughput and "Running Jobs" are the same.
- **F-32** Cancel returns the threads' ingredients to the network and the CPU's job keeps waiting for outputs that
  never come, as upstream. Breaking a craft core mid-craft: upstream drops the held grid items; the port's virtual
  job still finishes and credits the CPU (as Sunrise's assembler today) — no items are lost or duplicated.
- **F-33** Upstream saves each thread in the crafter's NBT (`#ct0..7`, `inv`, `buffer`); the port's in-flight crafts
  are saved with the CPU as `owed` and count as arrived on load (`autocraft.rs:2419-2460`), as for any assembler.
- **F-34** The terminal group's tooltip "Only accepts crafting pattern" needs a translatable line the access
  terminal's group word cannot carry (it holds item ids, `access_term.rs:68-82`) (D-10).
- **F-35** Upstream stores the show-in-terminal setting on every member; the port stores `pat_hide` on pattern cores
  only, the blocks the terminal lists. Same visible behaviour.
- **F-36** Every matrix block takes `REQUIRE_CHANNEL` but the matrix shares one channel; idle draw 0.5 AE/t a casing
  and 1 AE/t a core (a full 7×7×7: 218 × 0.5 + 125 = 234 AE/t).
- **F-37** Upstream's menu and texture live under `ae2:` (`assembler_matrix`, `guis/assembler_matrix.png`); the port
  uses `extendedae:` (as 3b's GUI textures).
- **F-39** Upstream's pattern core recipe takes `#expatternprovider:extended_pattern_provider` (block or part). No such
  tag exists in Sunrise (`rg extended_pattern_provider data` finds only `recipe/epp.json`) and the part is D-1
  blocked, so the recipe names `extendedae:ex_pattern_provider`; same result today.
- **F-38** Wrench dismantling stays engine-blocked (PARITY F-2, `src/wrench.rs:191`, `:437`).

## 9. Open decisions (recommended option first)

- **D-7 Seam shape.** (a) A core matrix registry (roles + an addon `MatrixRule`): `net.rs` forms it and gives it one
  channel, `autocraft.rs` treats pattern cores as providers whose assembler is any thread of the matrix's craft
  cores, `matrix.rs` serves the menu (§3). (b) Addon-run: a generic `CraftingProvider` seam (patterns, busy, push) plus
  a "device node in a multiblock" seam; the addon re-implements threads, timing, power, persistence and the output
  path that 3b already built in core, and still needs `net.rs` for the shared channel. (c) Pattern core as
  `HostKind::PatternProvider { slots: 36 }` and craft cores as `MolecularAssembler { threads: 8 }`: providers push
  only to their six neighbours, interior cores are not adjacent to each other in general, and providers bring return
  slots, blocking and lock modes the core lacks — rejected.
- **D-8 Where the shape rule lives.** (a) In the addon (`MatrixRule`), as AdvancedAE's quantum computer
  `ClusterRule`. (b) Core hard-codes ExtendedAE's cuboid rule (fewer trait methods; ExtendedAE logic in core).
- **D-9 Glass look.** (a) Static `glass/full` model, PARITY `deliberate difference`. (b) A multipart blockstate over
  six neighbour booleans set by the looks pass: edges join, corners do not; six more properties and writes per glass
  block for an approximation.
- **D-10 Terminal group tooltip.** (a) Icon and name only (the core item), tooltip dropped, PARITY `deliberate
  difference`. (b) Extend the group word with a translatable tooltip key (wire change in `access_term.rs` and
  `PatternProviderView`, API 1.5 addition).
- **D-11 Menu transport.** (a) Its own `NET_MTX` stream and button range in `matrix.rs`, reusing the access terminal's
  line format and `slot_action`. (b) Open a pattern access terminal view restricted to the matrix: fewer lines, but
  display modes, toolbar and title differ from upstream.
- **D-12 Size cap.** (a) Fixed at upstream's default (longest edge 7). (b) An ExtendedAE config file now, shared with
  `exBusMultiplier`, in its own later node.
