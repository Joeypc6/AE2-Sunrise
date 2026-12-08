# AdvancedAE — Slice 4 Spec (`aae4`)

This spec covers Slice 4 of the port of pedroksl's **AdvancedAE** (`forge/1.20.1` @ `3137d63403`, version
`1.3.6-1.20.1`, AE2 15.4.9, LGPL-3.0). Slice 4 adds the **Quantum Computer**: 8 crafting CPU blocks
(`quantum_unit`, `quantum_core`, `quantum_storage_128`, `quantum_storage_256`, `data_entangler`,
`quantum_accelerator`, `quantum_multi_threader`, `quantum_structure`), the cluster rule that makes them one CPU, their
capacity math, recipes, looks, names and tooltips.

Plan node `aae4-spec`. Base: `main` @ `ad8af29` (slices 1 and 2 merged). Slice 3 (`int/aae3`) is in flight and takes
API 1.4 and `docs/addon-api.md` §12, and edits `src/api/hosts.rs` and `src/autocraft.rs`. So this slice's seam is
**API 1.5, §13**, and it branches from `main` after `int/aae3` merges (D-6). The catalogue is `../PARITY.md`. The hard
rules of `aae1.md` §1 still apply: the path boundary, ownership, no fallbacks, the licence and saved data.

Every `file:line` below is at `ad8af29`. Where slice 3 shifts lines in `src/autocraft.rs` or `src/api/hosts.rs`, find
the place by the function name given beside the line.

## 0. Verified upstream facts and corrections

These facts were checked against upstream at `3137d63403`. The Java files are `common/blocks/AAECraftingUnitType.java`,
`AAECraftingUnitBlock.java`, `AAEAbstractCraftingUnitBlock.java`, `common/entities/AdvCraftingBlockEntity.java`,
`common/cluster/AdvCraftingCPU{Calculator,Cluster,}.java`, `common/logic/AdvCraftingCPULogic.java:136-152`,
`mixins/cpu/MixinCraftingService.java`, `gui/quantumcomputer/QuantumComputerMenu.java`,
`client/gui/QuantumComputerScreen.java`, `client/renderer/AAECraftingUnitModelProvider.java`,
`QuantumComputer{Internal,Structure}BakedModel.java`, `common/items/AAECraftingBlockItem.java`,
`common/definitions/{AAEBlocks,AAEConfig,AAEText}.java` and `datagen/AAEModelProvider.java:55-71`. The data and assets
checked are `src/generated/resources/{data,assets}/advanced_ae/**` and `src/main/resources/assets/advanced_ae/**`.

### 0.1 The blocks

| Id | English name | `AAECraftingUnitType` | Storage | Threads | Multiplier | Props | Item rarity |
|---|---|---|---|---|---|---|---|
| `quantum_unit` | Quantum Crafting Unit | `QUANTUM_UNIT` | 0 | 0 | — | metalProps | common |
| `quantum_core` | Quantum Computer Core | `QUANTUM_CORE` | 256 MiB | **8** (`acceleratorThreads`) | — | metalProps, `noOcclusion`, light from `LIGHT_LEVEL` | **epic** |
| `quantum_storage_128` | 128M Quantum Computer Storage | `STORAGE_128M` | 128 MiB | 0 | — | metalProps | common |
| `quantum_storage_256` | 256M Quantum Computer Storage | `STORAGE_256M` | 256 MiB | 0 | — | metalProps | **rare** |
| `data_entangler` | Quantum Data Entangler | `STORAGE_MULTIPLIER` | 0 | 0 | storage ×4 | metalProps | **epic** |
| `quantum_accelerator` | Quantum Computer Accelerator | `QUANTUM_ACCELERATOR` | 0 | **8** | — | metalProps | common |
| `quantum_multi_threader` | Quantum Computer Multi-Threader | `MULTI_THREADER` | 0 | 0 | co-processors ×4 | metalProps | **epic** |
| `quantum_structure` | Quantum Computer Structural Glass | `STRUCTURE` | 0 | 0 | — | glassProps, `noOcclusion` | common |

- MiB is `1024 × 1024 × n` bytes (`getStorageBytes`, `AAECraftingUnitType.java:29-31`).
- metalProps is strength 2.2 / 11 with iron sounds. glassProps is strength 2.2 / 11 with glass sounds.
- Block entity: `AdvCraftingBlockEntity extends AENetworkBlockEntity`. It is **not** a `CraftingBlockEntity`, so AE2's
  own crafting blocks never join a quantum cluster, and quantum blocks never join theirs.
- Grid node: `GridFlags.MULTIBLOCK, REQUIRE_CHANNEL`, so the whole multiblock takes one channel.
- Connectable sides: none while unformed. Once formed, the core connects up and down only and every other block
  connects on all six sides (`AdvCraftingBlockEntity.getGridConnectableSides`).
- Block state: `formed`, `powered`, `multiblocked` (in a cluster of more than one block) and `light_level` (0..15).
  The core's light is **12** when formed and powered, and 0 otherwise. Every other block's light is 0.
- Use: a formed and active block opens the `advanced_ae:quantum_computer` menu (`AAEAbstractCraftingUnitBlock.java:100-110`).
- Loot: each block drops itself, with `survives_explosion`. Tags: all 8 are in `minecraft:mineable/pickaxe` and in no
  other tag.
- Item tooltips (`AAECraftingBlockItem.addCheckedInformation`, gray), from `AAEText`:

| Block | Key (`gui.tooltips.advanced_ae.*`) | Text (en_us) | Args |
|---|---|---|---|
| accelerator | `AcceleratorThreads` | "Provides %d co-processing threads per block." | 8 |
| multi-threader | `MultiThreaderMultiplication` | "Multiplies the amount of co-processors in the Quantum Computer Multiblock by %d. Limited to %d per multiblock." | 4, 1 |
| entangler | `DataEntanglerMultiplication` | "Multiplies the total storage in the Quantum Computer Multiblock by %d. Limited to %d per multiblock." | 4, 1 |
| core | `CoreTooltip` | "Provides 256M crafting storage and %d co-processing threads." | 8 |
| structure | `QuantumStructureTooltip` | "Used in the outside layer of the Quantum Computer Multiblock. Maximum multiblock size is %1$dx%1$dx%1$d." | 7 |

### 0.2 Multiblock rules (`AdvCraftingCPUCalculator`)

AE2's `MBCalculator` takes the bounding box of the connected `AdvCraftingBlockEntity`s and needs **every position in
the box** to be one of them: it must be a full cuboid. Then:

1. **Size:** no axis spans more than `quantumComputerMaxSize`, which defaults to **7** (range 5..12).
   `checkMultiblockScale` uses `max − min > size − 1`.
2. A position is on the **boundary** when any coordinate equals the box's min or max.
3. Per block (`verifyInternalStructure`, `:114-188`):
   - `QUANTUM_CORE`: if the box is a single block (`min == max`), the cluster is **valid at once**, so a lone core is a
     CPU. Otherwise the core must be inside and there must be only one; a second core, or a core on the boundary,
     makes the cluster invalid.
   - `STRUCTURE`: must be on the boundary.
   - `STORAGE_MULTIPLIER` (entangler): must be inside, and there may be at most `quantumComputerMaxDataEntanglers`
     (default **1**, range 1..2).
   - `MULTI_THREADER`: must be inside, with at most `quantumComputerMaxMultiThreaders` (default **1**, range 1..2).
   - Every other type (unit, both storages, accelerator) must be inside.
4. The cluster needs a core and some storage. The core's 256 MiB counts as storage, so any shape with a core has it.

So the valid shapes are a lone core, or a cuboid 3..7 on every axis whose whole shell is structural glass, with
exactly one core inside and at most one entangler and one multi-threader. A 7×7×7 has a 5×5×5 inside (125 blocks).

### 0.3 Capacity math (`AdvCraftingCPUCluster.addBlockEntity` `:129-159`, `recalculateRemainingStorage` `:161-171`, `getCoProcessors` `:297-301`)

```
storage      = Σ storage bytes                      (core 256 MiB, storages 128 / 256 MiB)
storageMult  = Σ entangler multipliers              (4 each)
total bytes  = storageMult > 0 ? storage × storageMult : storage
threads      = Σ accelerator threads                (core 8, accelerator 8)
threadMult   = Σ multi-threader multipliers         (4 each)
co-processors= threadMult > 0 ? threads × threadMult : threads
```

The multipliers **add up**: two entanglers at 4 each give ×8, not ×16. Each job then runs `co-processors + 1`
pattern pushes a tick (`AdvCraftingCPULogic.java:136`), which is AE2's own rule.

Worked values with the defaults:

| Shape | Bytes | Co-processors |
|---|---:|---:|
| Lone core | 268 435 456 | 8 |
| 3×3×3: 26 glass and a core | 268 435 456 | 8 |
| 5×5×5 of §5.3: core, entangler, multi-threader, 2 × 256M, 2 × 128M, 2 accelerators, 18 units | (256 + 512 + 256) MiB × 4 = **4 294 967 296** | (8 + 16) × 4 = **96** |

### 0.4 Several jobs: what upstream really does (correction)

The brief, and PARITY's row "Several crafting jobs at once (multi-threaders, data entanglers)", tie parallel jobs to
the multi-threader and the entangler. Upstream doesn't: **no block limits or adds jobs.**

- `AdvCraftingCPUCluster` keeps `activeCpus: HashMap<UUID, AdvCraftingCPU>` (`:36`). `submitJob` (`:219-236`) makes a
  new `AdvCraftingCPU` holding exactly `plan.bytes()` of the pool, while `remainingStorage` (`:161-171`) still covers
  it. So the number of parallel jobs is bounded only by the bytes.
- Every job CPU gets the cluster's **full** co-processor count (`AdvCraftingCPU.getCoProcessors` → `cluster.getCoProcessors`).
- `MixinCraftingService` adds the clusters to AE2's crafting service. `getCpus` (`:262-272`) lists each running job,
  plus one "remaining capacity" CPU per cluster. CPU selection (`:216-260`) picks preferred mode first, then the most
  co-processors, then the least storage, and then *submits into the cluster*.
- The multi-threader multiplies co-processors, and the entangler multiplies bytes. Both work the same in a
  single-job CPU.

### 0.5 Recipes (`src/generated/resources/data/advanced_ae/recipes/`, all `category` `misc`, count 1)

| File | Type | Recipe |
|---|---|---|
| `quantumunit` | shapeless | `ae2:crafting_unit`, `ae2:singularity`, 2 × `advanced_ae:quantum_processor` |
| `quantumcore` | shaped | `SES`/`AUT`/`SES`; S `ae2:singularity`, E `advanced_ae:shattered_singularity`, A `advanced_ae:quantum_accelerator`, U `advanced_ae:quantum_unit`, T `advanced_ae:quantum_storage_256` |
| `quantumstorage128` | shaped | `ECE`/`CUC`/`ECE`; E shattered singularity, C `advanced_ae:quantum_storage_component`, U quantum unit |
| `quantumstorage256` | shapeless | shattered singularity, 2 × `advanced_ae:quantum_storage_128`, quantum unit |
| `quantumdataentangler` | shaped | `QQQ`/`SUS`/`SCS`; Q `quantum_storage_256`, S shattered singularity, U quantum unit, C `quantum_core` |
| `quantumaccel` | shaped | `EQE`/`QUQ`/`EQE`; E shattered singularity, Q `quantum_processor`, U quantum unit |
| `quantummultithreader` | shaped | `QQQ`/`AUA`/`ACA`; Q quantum processor, A `quantum_accelerator`, U quantum unit, C `quantum_core` |
| `quantumstructure` | shaped | `QSQ`/`S S`/`QSQ`; Q `ae2:quartz_glass`, S `ae2:sky_stone_block` |

Every AE2 id was checked to exist under `assets/ae2/items/`: `crafting_unit`, `singularity`, `quartz_glass` and
`sky_stone_block`. The `advanced_ae` ones come from slices 2 and 4.

### 0.6 Looks

- **Unformed** (`AAEModelProvider.java:55-71`): unit, both storages, entangler, accelerator and multi-threader use
  `cube_all` of `advanced_ae:block/crafting/<id>` (16×16 PNGs). The item model is the same block model.
- **Formed:** built-in baked models (`AAEClient.initBuiltInModels`, `AAECraftingUnitModelProvider`).
  - Every non-structure block uses `QuantumComputerInternalBakedModel`, so all six look the same once formed. It is a
    connected-texture cube of `quantum_internal_formed_face` + `_formed_sides`, which connects to any non-structure
    quantum block. When powered it adds the emissive edge glow `quantum_internal_powered_sides` (16×32, 2 frames,
    interpolated, 50 ticks), and a face animation: `quantum_internal_powered_animation` (32×224, 7 frames of 32×32,
    2 ticks each) on the sides, and `_tb` (16×32, 2 frames, interpolated, 50 ticks) on the top and bottom.
  - Structural glass always uses `QuantumComputerStructureBakedModel` (translucent, connecting to other glass, inner
    faces drawn). Its textures are `quantum_structure_formed_face` + `_formed_sides`, plus the emissive
    `quantum_structure_powered_sides` (16×192, 12 frames, interpolated, 25 ticks) when powered. The item model is
    `cube_all` of `quantum_structure`, translucent.
  - Core blockstate (`blockstates/quantum_core.json`): unformed, or formed and unpowered alone →
    `block/quantum_core` (Blockbench). Formed, powered and alone → `block/quantum_core_formed_on`, which adds the
    animated `quantum_core_nucleus`, 32×224 at 2 ticks a frame. Formed in a multiblock → the internal CT model. The
    item model is `quantum_core_formed_on`.
- The `*_formed_sides` sheet is a compact CTM sheet with four 8×8 quarters. Top-left is the outer corner (rows 0-1
  and columns 0-1). Top-right is an inner corner. Bottom-left is the vertical edge (columns 0-1), and bottom-right is
  the horizontal edge (rows 8-9). This was read from the PNG alpha.
- `ConnectedTexturesBaseBakedModel`, the CT renderer, is **AE2AddonLib** (GPL-3.0). It is not read, copied or
  relied on. Only AdvancedAE's own textures (LGPL-3.0, art by Jm3) are used.

### 0.7 Menu and NBT

- Menu `advanced_ae:quantum_computer`: `QuantumComputerMenu extends CraftingCPUMenu`. Its screen style is
  `assets/ae2/screens/quantum_computer.json`, which only includes `crafting_status.json`. The screen is AE2's CPU
  screen with a selection-mode toggle and a CPU list (`AdvCpuSelectionList`) of the cluster's job CPUs plus the
  remaining capacity. With one job it is AE2's CPU screen.
- NBT on the core block: `core` (bool). When it is the core, `cpuList` holds `[{key: UUID string, bytes: long, cpu:
  <AE2 CraftingCpuLogic NBT>}]` plus the config manager's `CPU_SELECTION_MODE`.

### 0.8 Config (`AAEConfig.java:180-223`, `[quantum computer]`)

| Key | Default | Range |
|---|---:|---|
| `quantumComputerMaxSize` | 7 | 5..12 |
| `quantumComputerAcceleratorThreads` | 8 | 4..16 |
| `quantumComputerMaxMultiThreaders` | 1 | 1..2 |
| `quantumComputermaxDataEntanglers` (sic) | 1 | 1..2 |
| `quantumComputerMultiThreaderMultiplication` | 4 | 2..8 |
| `quantumComputerDataEntanglerMultiplication` | 4 | 2..8 |

## 1. AE2 core seam check

### 1.1 What exists and works for these blocks

| Need | Where | Verdict |
|---|---|---|
| Register a CPU block | `api::hosts::register_cpu_block` `src/api/hosts.rs:528-535` calls `devices::register_device_blocks` (`src/devices.rs:99`), so the block gets AE2's `Device` block entity part | Works |
| It is a crafting block | `net::is_crafting` `src/net.rs:269-272` includes `cpu_role(block).is_some()`. `base_of` (`src/api/hosts.rs:584-594`) maps it to `ae2:crafting_unit`, so `node_kind` gives `device(1.0)` (`src/net.rs:286`), and `shows_power` (`:332-339`) sets `powered` | Works |
| One channel for the cluster | Multiblock grouping, `src/net.rs:1326-1350` (`graph.set_multiblock`) | Works (but see G2) |
| Shape rule | `ClusterRule { owns, valid }` `src/api/hosts.rs:519-525`, asked from `net::crafting_clusters` `src/net.rs:1153-1173` through `cluster_valid` (`hosts.rs:715-718`) | Works for every rule in §0.2 |
| Formed look state | `apply_looks` `src/net.rs:1700-1716` sets `structure` and `side_*` on every crafting block that has them | Works |
| Saving the job | `crafting_tick` `src/autocraft.rs:2282-2300` stores the CPU text as `ae2:cpu` on the cluster's lowest block. `devices.rs:716-717` runs it for every `is_crafting` block, and `restore_cpu` (`:2371`) reads it back | Works |
| CPU screen | `devices::use_block` `src/devices.rs:464`, `:501` (formed and online) → `open_block_menu` `:537` → `p.open_menu` on the block entity's **declared container** | **Gap G3** |
| Storage bytes and co-processors | `refresh_cpus` `src/autocraft.rs:945-990`. Bytes come from the sum of `storage_bytes` (`:929-940`, `CpuRole::Storage`); co-processors from the sum of `CpuRole::Accelerator` (`:956-966`) | **Gap G1** |

### 1.2 Gaps

- **G1 — capacity is a per-block sum.** `CpuRole` (`src/api/hosts.rs:506-517`) has `Unit`, `Storage{bytes}`,
  `Accelerator{threads}` and `Monitor`. The core is both storage and threads. The entangler and the multi-threader
  are cluster-wide multipliers, and they add before they multiply (§0.3). A per-block role can't say either.
- **G2 — clusters merge across kinds.** `crafting_clusters` floods over *any* `is_crafting` neighbour
  (`src/net.rs:1147`), and so does the channel grouping (`:1336`). So an `ae2:1k_crafting_storage` touching quantum
  glass joins the quantum cluster. The rule then refuses the whole thing, and **both CPUs stop working**. Upstream
  keeps them apart (§0.1). The existing test `hosts.rs:989` even expects a mixed cluster to be judged by the rule.
- **G3 — no menu.** `register_cpu_block` doesn't call `lib::declare_storage_for` (compare `register_host`,
  `hosts.rs:329`). AE2's crafting blocks get a one-slot container with `menu: "ae2:crafting_cpu"` from
  `Mod::container_of` (`src/lib.rs:319-330`, keyed on `net::is_crafting`). Without it, `open_menu` has nothing to
  open. The s0 probe (`docs/addon-api.md` §8.4) formed a CPU but never opened its screen.
- **G4 — no way to read a CPU in tests.** `/ae2debug` has `plan`, `plans` and `eta` (`src/lib.rs:555-556`,
  `src/ae2debug.rs`), but nothing lists a CPU's bytes and co-processors.

### 1.3 Decision: one job per Quantum Computer (D-2 (a)); no new CPU provider seam

Sunrise **does not** support several jobs per CPU cleanly. The evidence:

- `State.cpus: HashMap<(&'static str, Pos), Cpu>` (`src/autocraft.rs:324`): one entry per cluster, keyed by its
  lowest block.
- `Cpu { cpu: CraftingCpu, .. }` (`:271-279`) holds one `CraftingCpu`, whose `job: Option<CraftingJob>`
  (`src/execution.rs:267`) refuses a second job (`Err(SubmitError::CpuBusy)`, `:296`).
- `pick_cpu` (`src/autocraft.rs:1620-1631`) keeps only `!c.cpu.has_job()`, and `unsuitable` (`:1593`) counts busy
  CPUs.
- The saved form is one `job` block per cluster text (`crafting_tick` `:2282`, `restore_cpu` `:2371-2420`).
- The status list writes one `#list` row per `Cpu` (`:2019-2026`), numbered by `joint_cpus` (`:1313`).

Several jobs would mean a `Cpu` with job slots that share a byte pool, a new key for `State.cpus`, a save format with
several jobs, and status rows per slot. That is the D-2 (b) core change, and `PARITY.md:199` already records it as
engine-blocked. So the Quantum Computer forms **one** crafting CPU through the existing `register_cpu_block` +
`ClusterRule` seam. It has the full upstream byte and co-processor math (§0.3), so the entangler and the
multi-threader work as upstream. Only "several jobs share one cluster's bytes" is missing.

No `CpuClusterProvider` / `QuantumCpu` seam is added. It would only pay off with D-2 (b), and it would have to be
designed with the job-slot change, not before it.

## 2. Lane `aae4-seam` (serial, first; after `int/aae3` is on `main`)

**Owns:** `src/api/hosts.rs` (the CPU section, `:500-545` and `:705-720`), `src/net.rs` (`:1134-1150` and `:1326-1350`),
`src/autocraft.rs` (`refresh_cpus` `:945-970`, and a new `debug_cpus`), `src/lib.rs` (one `add_debug` line at `:556`),
`src/api/mod.rs` (the version line), `docs/addon-api.md` (§13), `src/addons/advanced_ae/mod.rs`
(`pub(crate) mod quantum;` only), and new files `src/addons/advanced_ae/quantum/{mod,wire,rule,blocks}.rs` (the wire
in full; `rule.rs` and `blocks.rs` as skeletons with frozen signatures and `todo!("aae4-rule")` /
`todo!("aae4-blocks")` bodies).

### 2.1 API 1.5 (`src/api/hosts.rs`)

```rust
/// What a formed cluster offers (ICraftingCPU.getAvailableStorage, getCoProcessors), when its rule works it out.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub struct CpuCapacity { pub bytes: i64, pub co_processors: i32 }
impl CpuCapacity { pub fn new(bytes: i64, co_processors: i32) -> Self }

pub trait ClusterRule: Send + Sync {
    fn owns(&self, block: &str) -> bool;
    fn valid(&self, blocks: &[(Pos, &str)]) -> bool;
    /// The cluster's bytes and co-processors (AdvCraftingCPUCluster's multipliers); None: AE2 sums its blocks'
    /// roles. Asked only for a cluster `valid` accepted.
    fn capacity(&self, blocks: &[(Pos, &str)]) -> Option<CpuCapacity> { let _ = blocks; None }
}

/// The capacity of a cluster's rule (autocraft::refresh_cpus); None: AE2's sum.
pub(crate) fn cluster_capacity(blocks: &[(Pos, &str)]) -> Option<CpuCapacity>;
/// Which rule a crafting block belongs to (its index in registration order); None: AE2's own cuboid family.
/// Crafting blocks join one cluster only within one family (MBCalculator.isValidBlockEntity).
pub(crate) fn cluster_family(block: &str) -> Option<usize>;
```

- Adding a method with a default body to a public trait is backward compatible: `TestRule` (`hosts.rs:977`) still
  compiles.
- `register_cpu_block` (`:528-535`) also calls `crate::declare_storage_for(r, block)` after
  `register_device_blocks` (**G3**). The block is recorded first, so `Mod::container_of` sees it as crafting.
- `api/mod.rs:201`: `API_VERSION` becomes `(1, 5)`. If `int/aae3` has not merged, stop and ask (D-6).

### 2.2 Core hooks

- **G2, `src/net.rs:1139-1150` (`crafting_clusters`).** Take `let fam = cluster_family(name);` at the start block.
  The flood adds `q` only when `is_crafting(b) && cluster_family(b) == fam`.
- **G2, `src/net.rs:1328-1340` (the channel grouping).** `wanted` stays as it is. For crafting blocks, the flood also
  needs `cluster_family(n) == cluster_family(start)`. Pylons are unchanged.
- **G1, `src/autocraft.rs:955-966` (`refresh_cpus`).** Build `ids: Vec<(Pos, &str)>`. Then
  `let (bytes, co) = match crate::api::hosts::cluster_capacity(&ids) { Some(c) => (c.bytes, c.co_processors), None => (<today's sums>) };`.
- **G4, `src/autocraft.rs`.** Add `pub(crate) fn debug_cpus(host, at, words) -> Vec<String>`, a `DebugFn`
  (`src/commands.rs:17`). `/ae2debug cpus <x> <y> <z>` answers one line per CPU on that position's grid
  (`grid_cpus`, `:1300`), in number order:
  `cpu <number> bytes=<n> co=<n> blocks=<n> busy=<0|1> mode=<m> at=<x>,<y>,<z>`, where `at` is the key block. With
  no grid it answers `cpus: no grid`. Register it in `src/lib.rs` beside `:556`:
  `commands::add_debug("cpus", autocraft::debug_cpus);`.

### 2.3 Wire: `src/addons/advanced_ae/quantum/wire.rs` (frozen once landed)

```rust
use crate::api::hosts::CpuRole;
use crate::addons::advanced_ae::{QUANTUM_UNIT_BLOCK, QUANTUM_CORE_BLOCK, /* … the 8 ids, mod.rs:47-54 */};

pub(crate) const MIB: i64 = 1024 * 1024;
// AAEConfig [quantum computer] defaults (D-3).
pub(crate) const MAX_SIZE: i32 = 7;
pub(crate) const ACCELERATOR_THREADS: i32 = 8;
pub(crate) const MAX_MULTI_THREADERS: usize = 1;
pub(crate) const MAX_DATA_ENTANGLERS: usize = 1;
pub(crate) const MULTI_THREADER_MULTIPLIER: i32 = 4;
pub(crate) const DATA_ENTANGLER_MULTIPLIER: i64 = 4;
pub(crate) const CORE_LIGHT: u8 = 12;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Kind { Unit, Core, Storage128, Storage256, Entangler, Accelerator, MultiThreader, Structure }

/// AAECraftingUnitType order.
pub(crate) const BLOCKS: [(&str, Kind); 8] = [/* unit, core, storage_128, storage_256, data_entangler,
                                                 quantum_accelerator, quantum_multi_threader, quantum_structure */];

pub(crate) fn kind_of(block: &str) -> Option<Kind>;
impl Kind {
    pub(crate) fn storage_bytes(self) -> i64;      // core 256 MiB, 128M 128 MiB, 256M 256 MiB, else 0
    pub(crate) fn threads(self) -> i32;            // core and accelerator ACCELERATOR_THREADS, else 0
    pub(crate) fn storage_multiplier(self) -> i64; // entangler DATA_ENTANGLER_MULTIPLIER, else 0
    pub(crate) fn thread_multiplier(self) -> i32;  // multi-threader MULTI_THREADER_MULTIPLIER, else 0
    /// The role AE2 sees per block: core and storages Storage{bytes}, accelerator Accelerator{threads}, others Unit.
    pub(crate) fn role(self) -> CpuRole;
}
```

`quantum/mod.rs`: `pub(crate) mod wire; pub(crate) mod rule; pub(crate) mod blocks;` and
`pub(crate) fn register(r: &mut dyn Registrar, cx: &RegistrationContext) { blocks::register(r, cx); }`.

Frozen skeletons:

```rust
// rule.rs
pub(crate) struct QuantumRule;
pub(crate) static RULE: QuantumRule = QuantumRule;
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Refusal { NotCuboid, TooBig, NoCore, TwoCores, CoreOnShell, StructureInside, InnerOnShell,
                          TooManyEntanglers, TooManyThreaders, NotQuantum }
pub(crate) fn verify(blocks: &[(Pos, &str)]) -> Result<(), Refusal>;
pub(crate) fn capacity(blocks: &[(Pos, &str)]) -> CpuCapacity;
impl ClusterRule for QuantumRule { /* owns: kind_of(b).is_some(); valid: verify(..).is_ok(); capacity: Some(capacity(..)) */ }
// blocks.rs
pub(crate) fn register(r: &mut dyn Registrar, cx: &RegistrationContext);
```

### 2.4 Tests (own files)

- `hosts.rs`: with no rule, `cluster_capacity` is None and `cluster_family` is None for `ae2:crafting_unit`. A rule's
  `capacity` comes back through `cluster_capacity`. A rule without `capacity` gives None. `register_cpu_block`
  records before declaring storage (a registrar mock sees `block_container` with menu `ae2:crafting_cpu`).
- `net.rs`: with nothing registered, `crafting_clusters` on today's test layouts gives the same clusters. With a test
  rule owning `t:q`, a 1×1×2 of `ae2:1k_crafting_storage` touching a `t:q` block gives two clusters, and the AE2 one
  still forms.
- `autocraft.rs`: a cluster whose rule gives `CpuCapacity::new(5, 7)` gets `storage_bytes == 5` and
  `co_processors == 7`. `debug_cpus` with no grid gives `cpus: no grid`.
- `api_version() == (1, 5)`.
- `docs/addon-api.md` **§13 Amendment aae4 (API 1.5)**: rows `hosts` / `CpuCapacity`, `ClusterRule::capacity` /
  `appeng.api.networking.crafting.ICraftingCPU.getAvailableStorage, getCoProcessors`; a note on the family split
  (`appeng.me.cluster.MBCalculator.isValidBlockEntity`) and on `register_cpu_block` declaring the CPU container.

## 3. Parallel lanes (all branch from `aae4-seam`)

| Lane | Owns | Needs | Size |
|---|---|---|---|
| `aae4-rule` | `src/addons/advanced_ae/quantum/rule.rs` | wire | 1 file |
| `aae4-blocks` | `src/addons/advanced_ae/quantum/blocks.rs` | wire, `rule::RULE` (frozen name) | 1 file |
| `aae4-data` | 8 block JSONs, 8 loot tables, 8 recipes | ids only | 24 files |
| `aae4-looks-base` | copied base textures, unformed and core models, item models, `items/*.json` | §3.4 names | ~40 files |
| `aae4-looks-ct` | `tools/advanced_ae/make_quantum_looks.py`, its inputs, and its outputs (CT textures, models, 8 blockstates) | §3.4 names | generator + output |

No two lanes share a file. Shared files (lang, creative tab, tags, README, PARITY, `advanced_ae/mod.rs`'s
`register_slice4`) belong to `aae4-integrate`.

### 3.1 `aae4-rule`

`verify` applies §0.2 exactly. All refusals are of the whole cluster.

1. Every block is a quantum block, else `NotQuantum`. The family split makes this unreachable in practice; keep it
   for safety.
2. A single block that is a core is `Ok`. A single block of any other kind is refused: `InnerOnShell` for the inner
   kinds, `NoCore` for structure.
3. Bounding box: `volume == blocks.len()`, else `NotCuboid`. Any span `> MAX_SIZE`, else `TooBig`.
4. Boundary per §0.2. Core inside and exactly one (`TwoCores`, `CoreOnShell`, `NoCore`). Structure on the boundary
   (`StructureInside`). Entanglers and multi-threaders inside, and within their limits. Every other kind inside
   (`InnerOnShell`).

`capacity` is §0.3, in i64 for bytes and i32 for co-processors. Its maximum at the defaults is 124 × 256 MiB × 4 and
(123 × 8 + 8) × 4 = 3968, which fit.

**Tests:** one refusal per `Refusal` variant. A lone core and a 3×3×3 shell + core are `Ok`, and 7×3×3 is `Ok` while
8×3×3 is `TooBig`. The capacity table of §0.3 is exact, including the 5×5×5 layout of §5.3. Two entanglers are
refused at the default limit, and with a test limit of 2, a hand-built count shows the multipliers add (`(4 + 4) = 8`).
Keep the limit a parameter of a private `verify_with(limits, ..)`, and have `verify` pass the wire's constants.

### 3.2 `aae4-blocks`

```rust
pub(crate) fn register(r: &mut dyn Registrar, _cx: &RegistrationContext) {
    for (id, kind) in wire::BLOCKS {
        crate::api::hosts::register_cpu_block(r, id, kind.role())
            .unwrap_or_else(|e| panic!("advanced_ae: cpu block {id}: {e}"));
    }
    crate::api::hosts::register_cluster_rule(&rule::RULE).unwrap_or_else(|e| panic!("advanced_ae: quantum rule: {e}"));
    for (id, kind) in wire::BLOCKS { if let Some(t) = Tooltip::of(kind) { let k = r.item_key(id); r.item_part(k, t); } }
}
```

- `Tooltip: ItemPart`, client side only, implements `tooltip`. It pushes one gray (`0xFFAAAAAA`, the colour AE2's lines
  use in `src/lib.rs:1104-1121`) `Text::translate("gui.tooltips.advanced_ae.<Key>", args)` per §0.1's table, with args
  from the wire constants. The structure's `%1$d` takes one arg.
- **Tests:** `Tooltip::of` is Some for exactly the 5 kinds of §0.1, with the right key and args. Each `role()`
  matches §0.1. Every `BLOCKS` id is one of `mod.rs:47-54`.

### 3.3 `aae4-data`

| File | Content |
|---|---|
| `data/advanced_ae/sunrise/block/<id>.json` × 7 (not structure) | Template `minecraft:beacon`, as `data/ae2/sunrise/block/crafting_unit.json`: `hardness` 2.2, `explosion_resistance` 11.0, `sounds` `minecraft:iron_block`, `light` 0. `state_properties` `side_{north,south,east,west,up,down}`, `structure` and `powered` (all boolean, default `false`), as `crafting_accelerator.json` |
| `quantum_core.json` | The above, plus `"state_light": {"properties": ["structure", "powered"], "values": {"true,true": 12}, "default": 0}` (the form of `data/ae2/sunrise/block/paint.json:45`), and `"components": {"minecraft:rarity": "epic"}` |
| `data_entangler.json`, `quantum_multi_threader.json` | `"components": {"minecraft:rarity": "epic"}` |
| `quantum_storage_256.json` | `"components": {"minecraft:rarity": "rare"}` |
| `quantum_structure.json` | Template `minecraft:glass` (as `quartz_glass.json`): `hardness` 2.2, `explosion_resistance` 11.0, with the same 8 state properties |
| `data/advanced_ae/loot_table/blocks/<id>.json` × 8 | Self-drop with `survives_explosion`, in `reaction_chamber.json`'s form |
| `data/advanced_ae/recipe/<file>.json` × 8 | §0.5 in the 26.x form of `quantum_storage_component.json` (string keys, `result.id`; `show_notification` true on shaped ones) |

**Check:** each file is valid JSON, and the block JSONs' property sets equal AE2's `crafting_accelerator.json`.

### 3.4 Looks: the names both looks lanes use

- Unformed: `advanced_ae:block/crafting/<id>` for the 6 inner kinds and the structure (`cube_all`). The structure's
  model sets `"render_type": "minecraft:translucent"`.
- Core: `advanced_ae:block/quantum_core` and `advanced_ae:block/quantum_core_formed_on` (upstream's Blockbench files).
- Formed CT: `advanced_ae:block/hz/quantum_internal_<N>` and `advanced_ae:block/hz/quantum_structure_<N>`, N 0..63
  (the side mask of AE2's `hz/crafting/unit_<N>` models).
- Powered overlays (each element `"light_emission": 15`, as `assets/ae2/models/block/hz/crafting/1k_storage_light_on.json`):
  `advanced_ae:block/hz/quantum_internal_lit_<N>`, `advanced_ae:block/hz/quantum_structure_lit_<N>`, and one
  `advanced_ae:block/hz/quantum_internal_face_lit` (face animation: sides `crafting/quantum_internal_powered_animation`,
  top and bottom `crafting/quantum_internal_powered_animation_tb`).

### 3.5 `aae4-looks-base`

| File | Content |
|---|---|
| `assets/advanced_ae/textures/block/crafting/{quantum_unit,quantum_core,quantum_core_out,quantum_core_nucleus,quantum_storage_128,quantum_storage_256,data_entangler,quantum_accelerator,quantum_multi_threader,quantum_structure,quantum_internal_powered_animation,quantum_internal_powered_animation_tb}.png` (+ upstream `.mcmeta`) | Upstream's, byte for byte |
| `assets/advanced_ae/models/block/crafting/<id>.json` × 7 | `{"parent": "minecraft:block/cube_all", "textures": {"all": "advanced_ae:block/crafting/<id>"}}`; the structure adds the translucent render type |
| `assets/advanced_ae/models/block/quantum_core.json`, `quantum_core_formed_on.json` | Upstream's, verbatim |
| `assets/advanced_ae/models/item/<id>.json` × 8 | Upstream's: the core parents `block/quantum_core_formed_on`, the structure is translucent `cube_all`, and the rest parent `block/crafting/<id>` |
| `assets/advanced_ae/items/<id>.json` × 8 | `{"model": {"type": "minecraft:model", "model": "advanced_ae:item/<id>"}}` |

Not copied: `quantum_structure_powered_sides_glowmask.png`, because the overlay is fully lit through
`light_emission`.

### 3.6 `aae4-looks-ct`

A generator, `tools/advanced_ae/make_quantum_looks.py` (stdlib and Pillow, as `tools/make_cables.py`), whose output is
committed. Its inputs are upstream's `quantum_{internal,structure}_formed_{face,sides}.png`,
`quantum_internal_powered_sides.png` and `quantum_structure_powered_sides.png`, copied byte for byte to
`tools/advanced_ae/quantum_looks/`.

1. **Mask mapping.** Read AE2's own `assets/ae2/models/block/hz/crafting/unit_<N>.json` (N 0..63). For each N and
   face, take the texture index M (0..15) it names. Reuse that face→M table, so the quantum blocks follow AE2-Sunrise's
   connected-texture scheme exactly. M bit 1 is the top edge, 2 the bottom, 4 the left and 8 the right; a set bit is
   an **open** edge with no cluster neighbour. The generator's `--selftest` checks this against the alpha of AE2's
   `hz/crafting/unit_0.png` and `unit_15.png`.
2. **Texture M** (16×16): start from `*_formed_face`. For each 8×8 quarter, with `h` its horizontal edge open and `v`
   its vertical edge open, lay the matching `*_formed_sides` quarter over it, mirrored to that quarter: `h && v` takes
   the outer corner (TL), `h` alone the horizontal edge (BR), and `v` alone the vertical edge (BL). The inner corner
   (TR) is unused, because a solid cuboid has none. Write
   `assets/advanced_ae/textures/block/hz/quantum_{internal,structure}_<M>.png`.
3. **Lit texture M:** the same rule applied frame by frame to the powered sides strip, with nothing under it. Write
   `…_lit_<M>.png` and `.mcmeta` with upstream's timing: internal interpolated at 50 ticks; structure interpolated at
   25 ticks over 12 frames.
4. **Models:** `hz/quantum_{internal,structure}_<N>.json` (`minecraft:block/cube` with the face→M textures, as AE2's;
   the structure is translucent), `hz/…_lit_<N>.json` (one 0..16 cube element with cullfaces and
   `light_emission: 15`), and `hz/quantum_internal_face_lit.json`.
5. **Blockstates:** `assets/advanced_ae/blockstates/<id>.json` × 8, as AE2's `1k_crafting_storage.json`.
   - Inner kinds: `{structure:false}` → `block/crafting/<id>`. 64 entries `{sides=N, structure:true}` →
     `hz/quantum_internal_<N>`. 64 entries `{sides=N, structure:true, powered:true}` → `hz/quantum_internal_lit_<N>`.
     `{structure:true, powered:true}` → `hz/quantum_internal_face_lit`.
   - Core: as the inner kinds, but the all-false-sides entries become `{structure:true, powered:false}` →
     `block/quantum_core` and `{structure:true, powered:true}` → `block/quantum_core_formed_on`. There is no face
     overlay when all sides are false. This is upstream's `multiblocked` read off the side flags.
   - Structure: `{structure:false}` → `block/crafting/quantum_structure`, then `hz/quantum_structure_<N>` and
     `_lit_<N>` as above.
6. `--check` regenerates into a temporary folder and fails on any difference from the committed files.

## 4. Integration (`aae4-integrate`, after all lanes)

1. `src/addons/advanced_ae/mod.rs:115`: `fn register_slice4(r, cx) { quantum::register(r, cx); }`.
2. **Lang** (`assets/advanced_ae/lang/en_us.json`): the 8 `block.advanced_ae.*` names of §0.1 and the 5 tooltip keys
   of §0.1, all upstream's text.
3. **Creative tab** (`data/advanced_ae/sunrise/creative_tab/main.json`): after `advanced_ae:quantum_alloy_slab`, the 8
   blocks in `AAEBlocks` order (unit, core, 128, 256, entangler, accelerator, multi-threader, structure).
4. **Tags:** add the 8 blocks to `data/minecraft/tags/block/mineable/pickaxe.json`. Add them to all 17
   `data/ae2/tags/block/cable_connects_*.json` too, as `ae2:crafting_unit` (`cable_connects_fluix.json:22`) and the
   Reaction Chamber (`:987`) are, so cables draw their arm to the glass.
5. **Asset test** (`src/addons/advanced_ae/quantum/assets_tests.rs`, `#[cfg(test)] mod` in `quantum/mod.rs`): every
   model a quantum blockstate names exists, and every texture those models name exists under `assets/`.
   Run `python3 tools/advanced_ae/make_quantum_looks.py --check`.
6. **README** (`docs/addons/advanced_ae/README.md`): Slice 4, the multiblock rules, the math, and one job per computer.
7. **PARITY**: §6's rows.
8. `cargo test` and `cargo sunrise-mod build` pass, with `POLICY_BANNED_WORDS` exported for the policy scan.

## 5. In-game tests (`aae4-ingame`)

Run with `WORLD=AE2TestAAE4 tests/ingame.sh tests/addons/advanced_ae/ingame.sh`. Replace the two slice 4 `skip`s at
`tests/addons/advanced_ae/ingame.sh:922-923`. Helpers:
`me_network` (`tests/lib/me.sh:5`), `me_node`, `me_insert`, `me_count`, `blockstate`, `put_pattern`,
`plan_begin`/`plan_wait` (`tests/ae2/lib.sh`), `aae_png`, `aae_diff`, `aae_px`, `aae_title`, `aae_reload` and
`kit_relaunch`. Add one helper, `aae_cpus(){ ae2say ae2debug cpus $*; }`.

Fixture: `me_network 300 100 0`. `Q0 = 299 100 3` is the box's lowest corner, and its face touches the cable at
`301 100 2`.

1. **Lone core.** `setblock 301 100 3 advanced_ae:quantum_core`.
   - `eventually` its state has `structure=true` and `powered=true`.
   - `aae_cpus 301 100 3` has one `cpu 1 bytes=268435456 co=8 blocks=1`.
   - A screenshot shows the nucleus model. The light at the block above, `c light` or a screenshot, is 12 or more
     there and 0 after `setblock 300 100 0 air` (power off).
2. **Minimum shell.** `fill 299 100 3 301 102 5 advanced_ae:quantum_structure` and `setblock 300 101 4 advanced_ae:quantum_core`.
   - All 27 are `structure=true`, and the cpus line is `bytes=268435456 co=8 blocks=27`.
3. **The 5×5×5** (`fill 299 100 3 303 104 7` glass, then `fill 300 101 4 302 103 6 advanced_ae:quantum_unit`, then):
   core `301 102 5`, entangler `300 101 4`, multi-threader `302 101 4`, 256M at `300 101 6` and `302 101 6`, 128M at
   `300 103 4` and `302 103 4`, and accelerators at `300 103 6` and `302 103 6`.
   - The cpus line is `bytes=4294967296 co=96 blocks=125`.
   - `me_node 301 100 3` is online, and the grid uses **one** channel for the 125 blocks.
4. **Refusals.** Each is applied to the 5×5×5 and then undone, each `eventually` gives `structure=false` on the core
   and no `cpu` line, and the computer re-forms after the undo:
   - glass inside (`301 101 5`);
   - a unit on the shell (`299 102 5`);
   - a second core (`301 103 5`);
   - a second entangler (`301 101 6`);
   - a second multi-threader;
   - an air hole in the shell.
   - Size: a 7×3×3 (glass with units and a core in the 5×1×1 inside) forms, and an 8×3×3 doesn't.
5. **Kinds stay apart (G2).** Put `ae2:1k_crafting_storage` against the shell's outside.
   - Both stay formed, and `aae_cpus` lists two CPUs: the quantum one unchanged, and `bytes=1024 co=0 blocks=1`.
6. **Screen (G3).** `face` the glass, then `c interact`.
   - `aae_title` is "Quantum Computer Structural Glass".
   - `shot qc-cpu-screen`: AE2's CPU screen with the 4 GB storage.
7. **A job.** Add a pattern provider, a molecular assembler and a crafting pattern for planks
   (`tests/addons/merequester/ingame.sh:104-108`), and store 4 oak logs.
   - `plan_begin`/`plan_wait` for 16 planks is ready, and `ae2debug plan … start` gives `^started `.
   - `eventually` 16 planks are in the network, and the cpus line shows `busy=0`.
8. **Persistence and breaking.**
   - Start a job that waits: a processing pattern (`put_pattern`) whose provider pushes logs into a chest, so nothing
     comes back.
   - `data get block 299 100 3` holds `ae2:cpu`.
   - `aae_reload`: the cpus line again shows `busy=1` with the same bytes and co-processors.
   - Break `303 104 7` (glass): the core turns `structure=false`, and the job's held logs are back in the network
     (`me_count`).
9. **Looks.**
   - `shot` the formed 5×5×5 powered, unpowered and broken. The formed and unformed glass differ (`aae_diff`), and the
     powered and unpowered differ.
   - Hold each of the 8 items in the hotbar: no missing-texture pixels.
   - Hover the 5 tooltip items (`aae_hover` in the inventory screen) and shoot each tooltip.
10. **Recipes.** A `minecraft:crafter` (slice 2's §6.4 pattern) makes each of the 8 from §0.5.

## 6. PARITY rows (from `aae4-integrate`, statuses from `aae4-ingame`)

- The 8 Block rows: missing → untested, then Same on §5's evidence.
- "Quantum computer recipes": missing → untested → Same.
- Quantum Computer section, replacing the current three rows:

| Feature | Status | Notes |
|---|---|---|
| Multiblock forms from the quantum blocks around one core (cuboid ≤ 7, glass shell, one core, ≤ 1 entangler and ≤ 1 multi-threader inside; a lone core is a CPU) and shows as one crafting CPU | untested | Slice 4 |
| Capacity: storages and core bytes × entanglers (summed), core and accelerator threads × multi-threaders (summed) | untested | Slice 4 |
| Several crafting jobs sharing one computer's bytes | engine-blocked | D-2: Sunrise's CPU runs one job (`docs/addon-api.md` §6); upstream makes a job CPU per submit (§0.4), and no block limits the count |
| Menu `advanced_ae:quantum_computer` (job list and remaining capacity) | deliberate difference | AE2's `ae2:crafting_cpu` screen, the same with one job |
| Config: max size, accelerator threads, multi-threader and entangler limits and multipliers | deliberate difference | Upstream's defaults, fixed (D-3) |
| Formed looks: connected textures, powered glow and face animation, core nucleus | deliberate difference | AE2-Sunrise's 64-state CT scheme from AdvancedAE's own textures; the composition is ours, not AE2AddonLib's renderer; unformed glass doesn't connect, inner faces of the glass aren't drawn, and inner blocks don't draw a seam against the glass (D-4) |
| Core connects to the grid only up and down when formed | deliberate difference | Sunrise's crafting blocks open every side; the core is never on the shell, so nothing outside reaches it either way |

## 7. Lane order and ownership

| Lane | After | Owns |
|---|---|---|
| `aae4-seam` | `main` with `int/aae3` merged | §2 |
| `aae4-rule` | `aae4-seam` | `quantum/rule.rs` |
| `aae4-blocks` | `aae4-seam` | `quantum/blocks.rs` |
| `aae4-data` | `aae4-seam` | §3.3 |
| `aae4-looks-base` | `aae4-seam` | §3.5 |
| `aae4-looks-ct` | `aae4-seam` | §3.6 |
| `aae4-integrate` | all of the above | §4 |
| `aae4-ingame` | `aae4-integrate` | `tests/addons/advanced_ae/ingame.sh`; PARITY statuses from its evidence |

The five lanes after the seam run at once. `aae4-data`, `aae4-looks-base` and `aae4-looks-ct` don't need the seam's
code, and can start from `main` if the seam is late.

## 8. Findings and open decisions (recommended option first)

**Findings**

- **F-1 (G2)**: Sunrise merges touching crafting blocks of different kinds into one cluster, so a registered rule
  kills an AE2 CPU that touches it (`src/net.rs:1147`, `:1336`). It is fixed in `aae4-seam`.
- **F-2 (G3)**: `register_cpu_block` declares no container, so an addon CPU block can't open the CPU screen
  (`src/api/hosts.rs:528-535` vs `:329`). It is fixed in `aae4-seam`.
- **F-3**: PARITY's row "Several crafting jobs at once (multi-threaders, data entanglers)" misreads upstream. Parallel
  jobs come from the cluster's byte pool, and the multi-threader and entangler only multiply (§0.4). §6 rewrites it.
- **F-4**: The formed look's renderer upstream is AE2AddonLib's GPL `ConnectedTexturesBaseBakedModel`. The port
  composes from AdvancedAE's LGPL textures only.
- **F-5**: Slice 3 also bumps the API and edits `hosts.rs` and `autocraft.rs`, so this slice's version and section
  numbers depend on its merge (D-6).

**Decisions**

- **D-1 Capacity seam.**
  - (a) `ClusterRule::capacity` with a default body (§2.1). The cluster math stays in the addon, and AE2 gains one
    optional hook.
  - (b) New `CpuRole` variants (`Core{bytes, threads}`, `StorageMultiplier{factor}`, `ThreadMultiplier{factor}`).
    That puts AdvancedAE's additive-multiplier rule into AE2's `refresh_cpus`.
- **D-2 Parallel jobs** (`docs/addon-api.md` D-2, recorded as engine-blocked).
  - (a) Keep one job per computer in this slice (§1.3), and leave the PARITY row engine-blocked.
  - (b) A later core node gives `Cpu` job slots sharing a byte pool, with the save and status-list changes listed in
    §1.3. It would then add `ClusterRule::parallel(&self) -> bool`.
- **D-3 Config.** No addon config loader exists: ME Requester's `parse_config_entries`
  (`src/addons/merequester/block/mod.rs:63`) is only called from its tests.
  - (a) Upstream's defaults as wire constants, with a deliberate difference row.
  - (b) Add a config file loader for addons first. That is a separate seam.
- **D-4 Formed look.**
  - (a) The generated 64-state CT of §3.6, with emissive overlays through `light_emission`. Upstream's look within
    AE2-Sunrise's scheme.
  - (b) Also have the inner blocks draw a seam against the glass, as upstream's `shouldConnect` does. That needs a
    `ClusterRule::connects(a, b)` hook in `apply_looks` (`src/net.rs:1700-1716`).
  - (c) No CT: the unformed models when formed, plus a lit overlay.
- **D-5 Lone core.** Upstream makes a lone core a CPU (`min == max` → valid).
  - (a) Keep it, which is faithful.
  - (b) Require the shell. That isn't upstream.
- **D-6 Order with slice 3.**
  - (a) `aae4-seam` branches after `int/aae3` merges, and takes API 1.5 / §13.
  - (b) Start now on `main` and rebase. The `hosts.rs` and `autocraft.rs` hunks are in other functions, but the
    version line and section number would conflict.
