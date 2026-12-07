//! The open key-type registry (lane s0-seam-keys; docs/addon-api.md, seam 3).
//!
//! AE2 stores items and fluids; a mod adds its own kind of stack (Applied Mekanistics' chemicals) as a key type: an
//! id, how its amounts read, how many fit a cell's byte, and a bridge to blocks (how it goes into and out of a
//! block's face, what a block holds) and to screens (its icon and name). Its keys are `AeKey`s like any other: a cell,
//! a CPU, a terminal and the crafting plan take them without knowing the type.
//!
//! Items (`ae2:i`) and fluids (`ae2:f`) are the two built-in types and keep their `KeyType::Items` / `KeyType::Fluids`
//! names. A registered type's `KeyType` is a number given at registration, in order: never save it, save the key
//! (`storage::key_to_string`, which writes the type's id). Register in the mod's `register` hook, on both sides, so
//! the client's numbers match the server's; the registry is sealed at the first level load.
//!
//! Mirrors: `appeng.api.stacks.AEKeyType` (getId, getAmountPerUnit, getAmountPerOperation, getAmountPerByte,
//! getUnitSymbol, getDescription, supportsFuzzyRangeSearch, transferFactor), `appeng.api.stacks.AEKeyTypes.register`,
//! `appeng.api.behaviors.StackImportStrategy` / `StackExportStrategy` / `ExternalStorageStrategy` (the capability
//! bridge), `appeng.api.client.AEKeyRendering.register` (icon and name).

use super::{Actionable, AeKey, ApiError, KeyType, Pos};
use mod_api::{ClientHost, Direction, DrawContext, LevelRef, ServerHost};

/// What a key type is (AEKeyType's getters). Built with `new` and the `with_*` setters.
#[derive(Clone, Copy, Debug, PartialEq)]
#[non_exhaustive]
pub struct KeyTypeSpec {
    /// The type's id, `modid:name` (AEKeyType.getId): written into every saved key of the type.
    pub id: &'static str,
    /// The lang key of its name in screens (AEKeyType.getDescription).
    pub description: &'static str,
    /// The amount one shown unit is (fluids: 1000 mB a bucket).
    pub amount_per_unit: i64,
    /// The amount one bus or provider operation moves for one item's worth (fluids: 125).
    pub amount_per_operation: i64,
    /// The amount one byte of a storage cell holds (fluids: 8000).
    pub amount_per_byte: i64,
    /// The unit after an amount (`B` for fluids); None for none.
    pub unit_symbol: Option<&'static str>,
    /// How much one AE moves (StorageHelper's transfer factor; fluids: 1000).
    pub transfer_factor: f64,
    /// Whether fuzzy cards match its keys by damage (items only in AE2).
    pub fuzzy_range_search: bool,
}

impl KeyTypeSpec {
    /// A type counted one by one, as items are: 1 a unit, 1 an operation, 8 a byte, no unit symbol, one AE a unit.
    pub fn new(id: &'static str, description: &'static str) -> Self {
        Self {
            id,
            description,
            amount_per_unit: 1,
            amount_per_operation: 1,
            amount_per_byte: 8,
            unit_symbol: None,
            transfer_factor: 1.0,
            fuzzy_range_search: false,
        }
    }

    /// Counted in sub-units, as fluids are (1000 a unit, `B`): per unit, per operation, per byte, its symbol, and
    /// the transfer factor (per unit, as AE2's fluids).
    pub fn with_units(self, per_unit: i64, per_operation: i64, per_byte: i64, symbol: Option<&'static str>) -> Self {
        Self {
            amount_per_unit: per_unit,
            amount_per_operation: per_operation,
            amount_per_byte: per_byte,
            unit_symbol: symbol,
            transfer_factor: per_unit as f64,
            ..self
        }
    }
}

/// How a key type's stacks reach blocks, and how screens show them. Every method has the block's level and the face
/// AE2 acts on (the side of the target block facing the bus, provider or storage bus).
pub trait KeyBridge: Send + Sync {
    /// Up to `amount` of `key` into the block at `pos` through `face`; what went in (or would, `Simulate`).
    /// StackExportStrategy.transfer / ExternalStorageStrategy's MEStorage.insert.
    fn insert(&self, host: &mut dyn ServerHost, level: LevelRef, pos: Pos, face: Direction, key: &AeKey, amount: i64, mode: Actionable) -> i64;

    /// Up to `amount` of `key` out of the block at `pos` through `face`; what came out (or would).
    /// StackImportStrategy.transfer / ExternalStorageStrategy's MEStorage.extract.
    fn extract(&self, host: &mut dyn ServerHost, level: LevelRef, pos: Pos, face: Direction, key: &AeKey, amount: i64, mode: Actionable) -> i64;

    /// What the block at `pos` holds of this type through `face` (a storage bus lists it; an import bus picks from
    /// it). ExternalStorageStrategy's MEStorage.getAvailableStacks.
    fn list(&self, host: &mut dyn ServerHost, level: LevelRef, pos: Pos, face: Direction) -> Vec<(AeKey, i64)>;

    /// Draws `key`'s 16×16 icon at `at` (AEKeyRendering.drawInGui). The client thread.
    fn draw(&self, host: &dyn ClientHost, d: &mut dyn DrawContext, key: &AeKey, at: [f32; 2]);

    /// `key`'s name as the lang has it (AEKeyRendering.getDisplayName). The client thread.
    fn name(&self, host: &dyn ClientHost, key: &AeKey) -> String;
}

/// AEKeyTypes.register: adds a key type and its bridge; its `KeyType`. Registering the same spec again answers the
/// same `KeyType` (a hook that runs twice); another spec under a taken id, or `ae2:i` / `ae2:f`, is refused, as is
/// a registration after the registry is sealed.
pub fn register_key_type(spec: KeyTypeSpec, bridge: &'static dyn KeyBridge) -> Result<KeyType, ApiError> {
    let _ = (spec, bridge);
    todo!("s0-seam-keys")
}

/// The key type with id `id` (`ae2:i`, `ae2:f`, or a registered one).
pub fn key_type(id: &str) -> Option<KeyType> {
    let _ = id;
    todo!("s0-seam-keys")
}

/// Every key type: the two built-in ones, then the registered ones in order.
pub fn key_types() -> Vec<KeyType> {
    todo!("s0-seam-keys")
}

/// What a key type is (the built-in ones answer AE2's values).
pub fn spec_of(kind: KeyType) -> KeyTypeSpec {
    let _ = kind;
    todo!("s0-seam-keys")
}

/// A key of a registered type: its id within the type (`mekanism:hydrogen`) and its other data (`""` for none; the
/// mod's own encoding, without `|`). Two keys are the same key when type, id and data are equal.
/// Panics for `KeyType::Items` (use `storage::key_of_stack`); `KeyType::Fluids` gives `AeKey::fluid`.
pub fn key(kind: KeyType, id: &str, data: &str) -> AeKey {
    let _ = (kind, id, data);
    todo!("s0-seam-keys: core::AeKey::of (added by s0-seam-hooks)")
}

// ---- Hooks: AE2's own code calls these (s0-seam-hooks puts the calls in). With nothing registered each answers
// what AE2 does today; a built-in type never reaches them.

/// The spec of a registered type, by its index (core::KeyType's getters for an index past the built-in two).
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn registered_spec(index: u16) -> KeyTypeSpec {
    unreachable!("key type {index}: no type is registered before s0-seam-keys lands")
}

/// The registered type with id `id` (core::KeyType::from_id past `ae2:i` / `ae2:f`); None with nothing registered.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn registered_by_id(id: &str) -> Option<KeyType> {
    let _ = id;
    None
}

/// A provider's push or an export bus's move of a registered type's key into a block face (autocraft::insert_into,
/// parts' export): what went in. 0 with nothing registered.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn insert_at(host: &mut dyn ServerHost, level: LevelRef, pos: Pos, face: Direction, key: &AeKey, amount: i64, mode: Actionable) -> i64 {
    let _ = (host, level, pos, face, key, amount, mode);
    0
}

/// An import bus's move of a registered type's key out of a block face: what came out. 0 with nothing registered.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn extract_at(host: &mut dyn ServerHost, level: LevelRef, pos: Pos, face: Direction, key: &AeKey, amount: i64, mode: Actionable) -> i64 {
    let _ = (host, level, pos, face, key, amount, mode);
    0
}

/// What a block face holds of every registered type (an import bus's candidates, a storage bus's listing). Empty
/// with nothing registered.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn list_at(host: &mut dyn ServerHost, level: LevelRef, pos: Pos, face: Direction) -> Vec<(AeKey, i64)> {
    let _ = (host, level, pos, face);
    Vec::new()
}

/// Draws a registered type's key (the terminals' and crafting screens' slots): false when `key` isn't one.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn draw(host: &dyn ClientHost, d: &mut dyn DrawContext, key: &AeKey, at: [f32; 2]) -> bool {
    let _ = (host, d, key, at);
    false
}

/// A registered type's key's name (screens::key_name): None when `key` isn't one.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn name(host: &dyn ClientHost, key: &AeKey) -> Option<String> {
    let _ = (host, key);
    None
}

/// Seals the registry (the first level load): later registrations are refused.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn seal() {}
