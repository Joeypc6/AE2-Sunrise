//! Host registration (lane s0-seam-hosts; docs/addon-api.md, seam 4).
//!
//! An addon's own blocks and items that AE2 runs as variants of its own hosts: a pattern provider or interface with
//! N slots (ExtendedAE's extended ones, AdvancedAE's), a bus part that moves faster or takes other cards, a storage
//! cell AE2 doesn't make (an infinity cell), crafting CPU blocks (AdvancedAE's quantum computer parts), and a
//! processing pattern that carries more than AE2's (AdvancedAE's directional pattern). The addon registers its blocks
//! and items itself (models, loot, recipes, names); these calls, made from the addon's `register` hook with its own
//! `Registrar`, give them AE2's block entity Part, storage, capabilities and part placement, and tell AE2's code what
//! each one is a variant of. AE2's code then runs them as its own: the same network node, ticks, screens and saves.
//!
//! A variant's menu: with AE2's slot count (9) it opens AE2's own screen; with another count the addon names its own
//! menu and draws it with `menu`'s helpers (AE2's button ids and slot layout stay the same).
//!
//! Mirrors: `appeng.helpers.patternprovider.PatternProviderLogicHost` and `PatternProviderLogic(IManagedGridNode,
//! host, patternInventorySize)`, `appeng.helpers.InterfaceLogicHost`, `appeng.api.parts.PartModels` /
//! `appeng.items.parts.PartItem`, `appeng.api.upgrades.Upgrades.add`, `appeng.api.storage.cells.ICellHandler` /
//! `StorageCells.addCellHandler` / `StorageCell`, `appeng.blockentity.crafting.CraftingBlockEntity` /
//! `ICraftingUnitType` (getStorageBytes, getAcceleratorThreads), `appeng.me.cluster.implementations.CraftingCPUCalculator`
//! (the cluster rule), `appeng.api.crafting.PatternDetailsHelper.registerDecoder` / `IPatternDetailsDecoder`
//! (a pattern item AE2 decodes), `appeng.api.crafting.IPatternDetails.pushInputsToExternalInventory` (where inputs go).

use super::{Actionable, AeKey, ApiError, Pos};
use mod_api::{Direction, Host, ItemStack, Registrar};

/// What an addon block or part item is a variant of.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub enum HostKind {
    /// A pattern provider block (`ae2:pattern_provider`) with `slots` pattern slots (9 in AE2; any count).
    PatternProvider { slots: usize },
    /// A pattern provider part (`ae2:cable_pattern_provider`): at most 9 slots (a cable bus side holds 18: nine
    /// patterns and nine returns; see docs/addon-api.md, the cable bus limit).
    PatternProviderPart { slots: usize },
    /// An interface block (`ae2:interface`) with `slots` config and storage slots (9 in AE2).
    Interface { slots: usize },
    /// An interface part (`ae2:cable_interface`): at most 9 slots, as the provider part.
    InterfacePart { slots: usize },
    /// An import bus part (`ae2:import_bus`).
    ImportBus,
    /// An export bus part (`ae2:export_bus`).
    ExportBus,
}

/// An addon block or part item and what it is.
#[derive(Clone, Copy, Debug, PartialEq)]
#[non_exhaustive]
pub struct HostSpec {
    /// The addon's block id (a block variant) or part item id (a part variant).
    pub id: &'static str,
    pub kind: HostKind,
    /// The menu it opens; None: AE2's own (only with AE2's slot count).
    pub menu: Option<&'static str>,
    /// AE per tick it draws on its grid; None: as AE2's host.
    pub idle_power: Option<f64>,
    /// A bus's items (or buckets) a run, times AE2's for the same cards (ImportBusPart/ExportBusPart's
    /// getOperationsPerTick); 1 for AE2's pace. Buses only.
    pub speed: u32,
    /// Cards it takes beyond AE2's host's, and how many of each (Upgrades.add).
    pub extra_cards: &'static [(&'static str, usize)],
}

impl HostSpec {
    /// `id` as a `kind`, with AE2's menu (only valid with 9 slots), idle power and pace, and no extra cards.
    pub fn new(id: &'static str, kind: HostKind) -> Self {
        Self { id, kind, menu: None, idle_power: None, speed: 1, extra_cards: &[] }
    }

    pub fn with_menu(self, menu: &'static str) -> Self {
        Self { menu: Some(menu), ..self }
    }

    pub fn with_idle_power(self, ae: f64) -> Self {
        Self { idle_power: Some(ae), ..self }
    }

    pub fn with_speed(self, speed: u32) -> Self {
        Self { speed, ..self }
    }

    pub fn with_extra_cards(self, cards: &'static [(&'static str, usize)]) -> Self {
        Self { extra_cards: cards, ..self }
    }
}

/// Makes `spec.id` an AE2 host of its kind: for a block, AE2's block entity Part, storage (container, tanks, FE) and
/// capabilities on a block entity type of the addon's (`r`); for a part item, AE2's cable bus placement. Call it
/// from the addon's `register` hook, after registering the block or item. Refused for a taken id, a part with more
/// than 9 slots, a slot count other than 9 without a menu, or a speed of 0.
pub fn register_host(r: &mut dyn Registrar, spec: HostSpec) -> Result<(), ApiError> {
    let _ = (r, spec);
    todo!("s0-seam-hosts: devices::register_device_blocks / register_part_items (added by s0-seam-hooks)")
}

/// The pattern slots of a provider (AE2's or a variant's), the config slots of an interface; None for anything else.
pub fn host_slots(block: &str) -> Option<usize> {
    let _ = block;
    todo!("s0-seam-hosts")
}

// ---- Storage cells (ICellHandler)

/// How full a cell is, for a drive's light (CellState).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub enum CellStatus {
    Empty,
    NotEmpty,
    TypesFull,
    Full,
}

/// A mounted cell's contents (StorageCell): what a drive or ME chest slot is to the network while mounted. AE2 asks
/// `persist` when the network closes it after a change and writes the stack back into the slot.
pub trait CellInventory: Send {
    fn insert(&mut self, key: &AeKey, amount: i64, mode: Actionable) -> i64;
    fn extract(&mut self, key: &AeKey, amount: i64, mode: Actionable) -> i64;
    /// Everything it holds (an infinity cell: its key at i32::MAX, as AE2's creative cell).
    fn list(&self) -> Vec<(AeKey, i64)>;
    fn status(&self) -> CellStatus;
    /// AE per tick it draws while mounted (StorageCell.getIdleDrain).
    fn idle_drain(&self) -> f64;
    /// Writes its changes into its item (StorageCell.persist); whether the stack changed.
    fn persist(&mut self, stack: &mut ItemStack) -> bool;
}

/// A kind of cell item AE2 doesn't make (ICellHandler).
pub trait CellHandler: Send + Sync {
    /// Whether `item` (an item id) is one of its cells (ICellHandler.isCell).
    fn is_cell(&self, item: &str) -> bool;
    /// The mounted contents of a stack of its cell (ICellHandler.getCellInventory); None: not mountable now.
    fn open(&self, host: &dyn Host, stack: &ItemStack) -> Option<Box<dyn CellInventory>>;
    /// The cell's status read from its item alone, for a drive's light while unmounted.
    fn status(&self, stack: &ItemStack) -> CellStatus;
    /// Its idle drain read from its item alone.
    fn idle_drain(&self, stack: &ItemStack) -> f64;
}

/// A basic storage cell of any key type, saved on its item as AE2's own cells are (BasicCellInventory over a
/// BasicStorageCell of `kind`): what an addon's handler opens for a cell that is AE2's cell for another key type
/// (Applied Mekanistics' chemical cells). `total_types` at most 63, as AE2's.
pub fn basic_cell(host: &dyn Host, stack: &ItemStack, kind: super::KeyType, total_bytes: i64, total_types: i32, idle_drain: f64) -> Box<dyn CellInventory> {
    let _ = (host, stack, kind, total_bytes, total_types, idle_drain);
    todo!("s0-seam-hosts: core::BasicCellInventory over cells::cell_inventory")
}

/// StorageCells.addCellHandler: drives and ME chests take this handler's cells. A handler claiming an AE2 cell id is
/// refused (AE2's cells stay AE2's).
pub fn register_cell_handler(handler: &'static dyn CellHandler) -> Result<(), ApiError> {
    let _ = handler;
    todo!("s0-seam-hosts")
}

// ---- Crafting CPU blocks

/// What a crafting CPU block is to its cluster (ICraftingUnitType).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub enum CpuRole {
    /// A plain unit (ae2:crafting_unit).
    Unit,
    /// Storage: bytes it adds (ICraftingUnitType.getStorageBytes).
    Storage { bytes: i64 },
    /// A co-processor: threads it adds (ICraftingUnitType.getAcceleratorThreads).
    Accelerator { threads: i32 },
    /// A monitor (shows the job's output).
    Monitor,
}

/// A cluster rule an addon's multiblock follows instead of AE2's (CraftingCPUCalculator: a full cuboid with at least
/// one storage block). Asked for every cluster with a block it `owns`.
pub trait ClusterRule: Send + Sync {
    /// Whether `block` is one of this rule's blocks (a cluster with one of them is judged by this rule).
    fn owns(&self, block: &str) -> bool;
    /// Whether the connected blocks form a working CPU.
    fn valid(&self, blocks: &[(Pos, &str)]) -> bool;
}

/// Makes the addon block `block` a crafting CPU block with `role` (AE2's block entity Part on the addon's type, as
/// `register_host`). Call it from the addon's `register` hook.
pub fn register_cpu_block(r: &mut dyn Registrar, block: &'static str, role: CpuRole) -> Result<(), ApiError> {
    let _ = (r, block, role);
    todo!("s0-seam-hosts: devices::register_device_blocks (added by s0-seam-hooks)")
}

/// Adds a cluster rule (the quantum computer's shape). Without one an addon's CPU blocks join AE2's cuboid rule.
pub fn register_cluster_rule(rule: &'static dyn ClusterRule) -> Result<(), ApiError> {
    let _ = rule;
    todo!("s0-seam-hosts")
}

// ---- Processing-pattern extensions

/// A pattern item AE2 decodes as one of its own, with data of its own (AdvancedAE's directional processing pattern:
/// each input's side). IPatternDetailsDecoder plus IPatternDetails.pushInputsToExternalInventory's targeting.
pub trait PatternExtension: Send + Sync {
    /// The pattern item it serves (`advanced_ae:advanced_processing_pattern`).
    fn item(&self) -> &'static str;
    /// Whether its patterns are processing patterns (pushed to machines) rather than crafting ones (assemblers).
    fn processing(&self) -> bool;
    /// The face of the machine input `input` (its index in the pattern; `key` what goes) goes into; `default` is the
    /// face AE2 would use. `definition` is the pattern's key: its components carry the extension's data.
    fn input_face(&self, definition: &AeKey, input: usize, key: &AeKey, default: Direction) -> Direction;
}

/// PatternDetailsHelper.registerDecoder: providers take and push this extension's pattern items.
pub fn register_pattern_extension(ext: &'static dyn PatternExtension) -> Result<(), ApiError> {
    let _ = ext;
    todo!("s0-seam-hosts")
}

// ---- Hooks: AE2's own code calls these (s0-seam-hooks puts the calls in). With nothing registered each answers
// exactly what AE2's code answers today.

/// The AE2 id an addon block or part item stands in for (`extendedae:ex_pattern_provider` → `ae2:pattern_provider`);
/// `id` itself for anything not registered.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn base_of(id: &str) -> &str {
    id
}

/// The menu a registered host opens (bus::menu_name); None: AE2's answer stands.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn menu_of(id: &str) -> Option<&'static str> {
    let _ = id;
    None
}

/// A provider's pattern slots (9 for AE2's).
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn provider_slots(block: &str) -> usize {
    let _ = block;
    9
}

/// An interface's config slots (9 for AE2's).
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn interface_slots(block: &str) -> usize {
    let _ = block;
    9
}

/// A bus's moves a run for AE2's `base` (its speed cards'): `base` for AE2's buses.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn bus_per_run(block: &str, base: i64) -> i64 {
    let _ = block;
    base
}

/// A registered host's limit for `card` beyond AE2's (parts::card_limit); None: AE2's answer stands.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn extra_card_limit(block: &str, card: &str) -> Option<usize> {
    let _ = (block, card);
    None
}

/// A registered host's idle power (net::node_kind); None: AE2's answer stands.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn idle_power(block: &str) -> Option<f64> {
    let _ = block;
    None
}

/// Whether a registered handler takes `item` as a cell (cells::is_cell_item).
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn is_addon_cell(item: &str) -> bool {
    let _ = item;
    false
}

/// A registered handler's mounted cell (storage::open's mount); None with nothing registered.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn open_cell(host: &dyn Host, stack: &ItemStack) -> Option<Box<dyn CellInventory>> {
    let _ = (host, stack);
    None
}

/// A registered handler's cell's status and idle drain read from its item (cells::cell_status, cells::idle_drain).
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn cell_item_state(stack: &ItemStack) -> Option<(CellStatus, f64)> {
    let _ = stack;
    None
}

/// What a registered CPU block is (net::is_crafting, autocraft's storage bytes and accelerator count).
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn cpu_role(block: &str) -> Option<CpuRole> {
    let _ = block;
    None
}

/// A registered rule's verdict on a cluster (net::crafting_clusters); None: AE2's cuboid rule judges it.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn cluster_valid(blocks: &[(Pos, &str)]) -> Option<bool> {
    let _ = blocks;
    None
}

/// A registered pattern item: whether it is processing (autocraft::is_pattern, autocraft::decode).
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn pattern_item(item: &str) -> Option<bool> {
    let _ = item;
    None
}

/// The face a processing pattern's input goes into (autocraft's push): `default` for AE2's patterns.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn input_face(definition: &AeKey, input: usize, key: &AeKey, default: Direction) -> Direction {
    let _ = (definition, input, key);
    default
}
