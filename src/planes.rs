//! The annihilation plane (AnnihilationPlanePart): items lying in front of it go into the network, and the block in
//! front is broken into it (a fluid source picked up as a bucket's worth), only when the network has room for all of
//! it. Its enchantments (Fortune, Silk Touch, Efficiency, Unbreaking...) are kept from its item and used as Java does,
//! on a diamond pickaxe it breaks with (`createBreakingTool`), and in the power it takes. Upstream's `annihilate`
//! (`../ae2-horizon/mixins/ae2/me.rs`) on the fork's `destroy_block` / `block_drops` with a tool and `entities_in`.

use crate::core::{Actionable, KeyCounter};
use crate::grid::MeStorage;
use crate::storage::Scope;
use crate::util::*;
use mod_api::*;

/// Where a plane keeps its item's components (its enchantments).
const ENCH: &str = "hz_item_components";

/// A plane's item components from its nbt: the port's own copy (a hosted part, or a block placed before Sunrise kept
/// them), else the block entity's `components`, which Sunrise fills from the placed item (BlockItem's
/// applyComponentsFromItemStack), as Java keeps them on the block entity.
fn plane_components(nbt: &Compound) -> Option<&Compound> {
    for key in [ENCH, "components"] {
        if let Some(Tag::Compound(c)) = nbt.get(&java(key)) {
            return Some(c);
        }
    }
    None
}

/// Where a plane keeps the UUID of the player who placed it (its grid node's owning player), as two longs.
const OWNER: &str = "hz_owner";

/// A plane placed by a player: its owner (IGridConnectedBlockEntity.setOwner) and, for an annihilation plane, its
/// item's components onto its block entity (a hosted part's are written by `bus::place`).
pub(crate) fn placed(host: &mut dyn ServerHost, event: &EntityPlaceEvent) {
    let Some(placer) = event.placer else { return };
    let Some(level) = here(&*host) else { return };
    let pos = [event.pos.x, event.pos.y, event.pos.z];
    let block = crate::net::block_id(&*host, level, pos);
    if block != "ae2:annihilation_plane" && block != "ae2:formation_plane" {
        return;
    }
    let owner = placer.uuid(host);
    let living = LivingRef::new(placer);
    let held = [Hand::Main, Hand::Off].into_iter().filter_map(|h| living.hand_item_owned(&*host, h)).find(|s| crate::cells::sid(s) == block);
    let components = if block == "ae2:annihilation_plane" { held.as_ref().and_then(|s| components_of(&*host, s)) } else { None };
    let Some(be) = host.block_entity(level, pos) else { return };
    let mut nbt = be.data(&*host).unwrap_or_default();
    if let Some(c) = components {
        nbt.insert(java(ENCH), Tag::Compound(c));
    }
    if let Some(u) = owner {
        set_owner(&mut nbt, u);
    }
    let _ = be.replace_data(host, nbt);
}

/// Notes `uuid` as the plane's owner in its nbt.
pub(crate) fn set_owner(nbt: &mut Compound, uuid: u128) {
    nbt.insert(java(OWNER), Tag::LongArray(vec![(uuid >> 64) as i64, uuid as i64]));
}

/// The UUID the plane's fake player acts as (GridNode.getOwningPlayerProfileId): its owner's, else AE2's
/// `FakePlayer.DEFAULT_UUID` (Platform.getFakePlayer with null), for a plane placed with no player.
fn owner_of(nbt: Option<&Compound>) -> u128 {
    match nbt.and_then(|n| n.get(&java(OWNER))) {
        Some(Tag::LongArray(v)) if v.len() == 2 => (u128::from(v[0] as u64) << 64) | u128::from(v[1] as u64),
        _ => FAKE_UUID,
    }
}

/// A plane's item's component patch (`minecraft:enchantments` among them).
pub(crate) fn components_of(host: &dyn Host, stack: &ItemStack) -> Option<Compound> {
    match stack.to_nbt(host)?.get(&java("components")) {
        Some(Tag::Compound(c)) if !c.is_empty() => Some(c.clone()),
        _ => None,
    }
}

/// AnnihilationPlanePart.exportSettings(DISMANTLE_ITEM) with AEBasePart's: a plane's item, dismantled or broken,
/// keeps the enchantments it was placed with (EnchantmentUtil.setEnchantments) and its custom name (CustomNameUtil),
/// from `nbt`, its block entity's or its hosted part's.
pub(crate) fn keep_components(stack: &mut ItemStack, nbt: &Compound) {
    let Some(c) = plane_components(nbt) else { return };
    let mut patch = Compound::new();
    for k in ["minecraft:enchantments", "minecraft:custom_name"] {
        if let Some(v) = c.get(&java(k)) {
            patch.insert(java(k), v.clone());
        }
    }
    if !patch.is_empty() {
        let _ = stack.set_components(patch);
    }
}

/// The block form's item components by level and position, for its drops (the drops hook is told no block entity
/// data while the entity is still in place): noted at each tick.
static PLACED_WITH: std::sync::LazyLock<std::sync::Mutex<std::collections::HashMap<(&'static str, Pos), Compound>>> = std::sync::LazyLock::new(Default::default);

fn note_placed_with(dim: &'static str, pos: Pos, nbt: &Compound) {
    let mut m = PLACED_WITH.lock().unwrap_or_else(|e| e.into_inner());
    match plane_components(nbt) {
        Some(c) => {
            let mut only = Compound::new();
            only.insert(java(ENCH), Tag::Compound(c.clone()));
            m.insert((dim, pos), only);
        }
        None => {
            m.remove(&(dim, pos));
        }
    }
}

/// A broken annihilation plane block (by a player, a blast, anything): its item with its enchantments and name.
pub(crate) fn block_drops(dim: &'static str, pos: Pos, block: &str, data: Option<&Compound>, drops: &mut PreparedBlockDrops<'_>) {
    if block != "ae2:annihilation_plane" {
        return;
    }
    let taken = PLACED_WITH.lock().unwrap_or_else(|e| e.into_inner()).remove(&(dim, pos));
    let Some(nbt) = data.cloned().or(taken) else { return };
    for i in 0..drops.len() {
        let Some(mut d) = drops.get_mut(i) else { continue };
        if !d.stack().is_some_and(|s| crate::cells::key_id(s.item()) == block && s.count() == 1) {
            continue;
        }
        if let Some(mut stack) = d.stack().and_then(|s| s.project()) {
            keep_components(&mut stack, &nbt);
            let _ = d.set_stack(stack);
        }
        break;
    }
}

/// The diamond pickaxe a plane breaks with, enchanted as the plane.
fn breaking_tool(host: &dyn Host, fields: &Fields) -> Option<ItemStack> {
    let mut nbt = Compound::new();
    nbt.insert(java("id"), Tag::String(java("minecraft:diamond_pickaxe")));
    nbt.insert(java("count"), Tag::Int(1));
    if let Some(c) = plane_components(&fields.nbt) {
        if let Some(e) = c.get(&java("minecraft:enchantments")) {
            let mut only = Compound::new();
            only.insert(java("minecraft:enchantments"), e.clone());
            nbt.insert(java("components"), Tag::Compound(only));
        }
    }
    ItemStack::from_nbt(host, &nbt)
}

/// The plane's enchantments: (id, level).
fn enchantments(fields: &Fields) -> Vec<(String, i32)> {
    enchantments_of(&fields.nbt)
}

/// polish: the same from a plane's (or hosted plane part's) nbt, for Jade.
pub(crate) fn enchantments_of(nbt: &Compound) -> Vec<(String, i32)> {
    let Some(c) = plane_components(nbt) else { return Vec::new() };
    let Some(Tag::Compound(e)) = c.get(&java("minecraft:enchantments")) else { return Vec::new() };
    // Either `{levels: {id: n}}` or `{id: n}`.
    let map = match e.get(&java("levels")) {
        Some(Tag::Compound(l)) => l,
        _ => e,
    };
    map.iter()
        .filter_map(|(k, v)| {
            let n = match v {
                Tag::Int(n) => *n,
                Tag::Byte(n) => i32::from(*n),
                Tag::Short(n) => i32::from(*n),
                _ => return None,
            };
            Some((k.to_string_lossy(), n))
        })
        .collect()
}

/// What FluidPickupStrategy.tryPickup answers.
enum Pickup {
    PickedUp,
    CantStore,
    CantPickup,
}

/// FluidPickupStrategy.tryPickup: `BucketPickup.pickupBlock` at `t` (`level_pickup_fluid`), kept only when the network
/// takes a block's worth of what came out (`AEFluidKey.AMOUNT_BLOCK`); a fluid in
/// `ae2:blacklisted/annihilation_plane` is left. The pickup sound and game event follow the pickup.
fn pickup_fluid(host: &mut dyn ServerHost, level: LevelRef, t: Pos, scope: Scope) -> Pickup {
    let blacklisted = |host: &mut dyn ServerHost, stack: &FluidStack| {
        let tags = host.tags();
        match (stack.key(), Identifier::parse("ae2:blacklisted/annihilation_plane").ok().and_then(|id| tags.key(&id))) {
            (Some(k), Some(tag)) => tags.fluid_in_tag(k, tag.typed::<FluidKey>()) == Some(true),
            _ => false,
        }
    };
    let picked = host.transaction(|host, tx| {
        let Ok(Some(stack)) = level.pickup_fluid(host, t, None, tx) else { return Err(Pickup::CantPickup) };
        if blacklisted(host, &stack) {
            return Err(Pickup::CantPickup);
        }
        let Some(id) = stack.key().and_then(|k| k.id(&*host).map(str::to_owned)) else { return Err(Pickup::CantPickup) };
        let key = crate::core::AeKey::fluid(&id, "");
        let n = i64::from(stack.amount);
        if crate::storage::simulate(host, scope, None, &key, n, true) < n {
            return Err(Pickup::CantStore);
        }
        Ok((key, n))
    });
    match picked {
        Ok((key, n)) => {
            crate::storage::insert(host, scope, None, &key, n);
            Pickup::PickedUp
        }
        Err(TransactionError::Aborted(p)) => p,
        Err(_) => Pickup::CantPickup,
    }
}

/// Blocks a plane never breaks (unbreakable ones, and `ae2:blacklisted/annihilation_plane`).
fn unbreakable(host: &dyn Host, block: &str) -> bool {
    if matches!(
        block,
        "minecraft:air" | "minecraft:cave_air" | "minecraft:void_air" | "minecraft:bedrock" | "minecraft:barrier" | "minecraft:end_portal" | "minecraft:end_portal_frame"
            | "minecraft:end_gateway" | "minecraft:nether_portal" | "minecraft:command_block" | "minecraft:chain_command_block" | "minecraft:repeating_command_block"
            | "minecraft:structure_block" | "minecraft:structure_void" | "minecraft:jigsaw" | "minecraft:light" | "minecraft:reinforced_deepslate" | "minecraft:moving_piston"
            | "minecraft:fire" | "minecraft:soul_fire"
    ) {
        return true;
    }
    // (`ae2:blacklisted/annihilation_plane` is empty in AE2; the fork's Host has no block tag test by name.)
    let _ = host;
    false
}

/// AnnihilationPlanePart's tick: TickRates.AnnihilationPlane (2 to 120 ticks: back to 2 after work, slower without).
pub(crate) fn annihilation_tick(host: &mut dyn ServerHost, pos: Pos, fields: &mut Fields) {
    let dim = host.dimension();
    if !is_hosted(pos) {
        note_placed_with(dim, pos, &fields.nbt);
    }
    if !crate::net::device_state(dim, pos).2 {
        return;
    }
    let wait = match fields.nbt.get(&java("hz_wait")) {
        Some(Tag::Int(n)) => *n,
        _ => 0,
    };
    if wait > 0 {
        fields.nbt.insert(java("hz_wait"), Tag::Int(wait - 1));
        return;
    }
    let (fastest, slowest) = crate::config::config().tick_rate("AnnihilationPlane");
    let rate = match fields.nbt.get(&java("hz_rate")) {
        Some(Tag::Int(n)) => *n,
        _ => fastest,
    };
    let worked = annihilate(host, pos, fields);
    let next = if worked { fastest } else { (rate + 1).min(slowest) };
    fields.nbt.insert(java("hz_rate"), Tag::Int(next));
    fields.nbt.insert(java("hz_wait"), Tag::Int(next - 1));
}

fn annihilate(host: &mut dyn ServerHost, pos: Pos, fields: &Fields) -> bool {
    let Some(level) = here(&*host) else { return false };
    let f = facing_dir(crate::bus::prop(&*host, level, pos, "facing").as_deref());
    let t = add(real(pos), f);
    let scope = Scope::Grid(pos);
    let mut worked = false;
    // Items lying in its block space (onEntityCollision): as much of each as fits.
    let lo = [f64::from(t[0]), f64::from(t[1]), f64::from(t[2])];
    for e in level.entities_in_owned(&*host, lo, [lo[0] + 1.0, lo[1] + 1.0, lo[2] + 1.0]).unwrap_or_default() {
        if !e.kind(&*host).is_some_and(crate::util::is_item_entity) {
            continue;
        }
        let ie = ItemEntityRef::new(e);
        let Some(stack) = ie.stack_owned(&*host) else { continue };
        let key = crate::cells::key_of(&*host, &stack);
        let stored = crate::storage::insert(host, scope, None, &key, i64::from(stack.count()));
        if stored > 0 {
            worked = true;
            match crate::cells::with_count(&stack, stack.count() - stored as u32) {
                Some(left) => {
                    let _ = ie.set_stack(host, Some(left));
                }
                None => {
                    let _ = e.discard(host);
                }
            }
        }
    }
    let name = crate::net::block_id(&*host, level, t);
    // FluidPickupStrategy.tryPickup: a fluid source (a waterlogged block's water, a bubble column's, a mod's) taken
    // as a bucket takes it, when the network has room for a block's worth; with no room, nothing is broken either.
    match pickup_fluid(host, level, t, scope) {
        Pickup::PickedUp => return true,
        Pickup::CantStore => return worked,
        Pickup::CantPickup => {}
    }
    if unbreakable(&*host, &name) || crate::bus::is_cell_block(&name) && is_hosted(pos) && real(pos) == t {
        return worked;
    }
    let tool = breaking_tool(&*host, fields);
    // ItemPickupStrategy.obtainBlockDrops: rolled with the owner's fake player as the breaker; everything it would
    // drop must fit, else nothing is broken.
    let breaker = host.fake_player(level, owner_of(Some(&fields.nbt)), "[AE2]").map(|p| p.entity());
    let Ok(Some(drops)) = level.block_drops(host, t, tool.as_ref(), breaker) else { return worked };
    let keys: Vec<(crate::core::AeKey, i64)> = drops.iter().map(|d| (crate::cells::key_of(&*host, d), i64::from(d.count()))).collect();
    if keys.iter().any(|(k, n)| crate::storage::simulate(host, scope, None, k, *n, true) < *n) {
        return worked;
    }
    // calculateEnergyUsage: 1 + the block's hardness + the items, times 8 a level of the other enchantments and
    // 0.85 a level of Efficiency; Unbreaking makes it free but one time in (level + 1).
    let enchants = enchantments(fields);
    let lvl = |id: &str| enchants.iter().find(|(e, _)| e == id).map_or(0, |(_, l)| *l);
    let hardness = level.block_state(&*host, t).and_then(|st| host.block_states().destroy_speed(st)).unwrap_or(0.0).max(0.0);
    let dropped: i64 = keys.iter().map(|(_, n)| *n).sum();
    let mut power = 1.0 + f64::from(hardness) + dropped as f64;
    let mut use_power = true;
    if !enchants.is_empty() {
        let efficiency = lvl("minecraft:efficiency");
        let unbreaking = lvl("minecraft:unbreaking");
        if unbreaking > 0 {
            use_power = (crate::world::rand() * f64::from(unbreaking + 1)) < 1.0;
        }
        let others: i32 = enchants.iter().map(|(_, l)| *l).sum::<i32>() - efficiency - unbreaking;
        power *= f64::from(if others > 0 { 8 * others } else { 1 }) * 0.85f64.powi(efficiency);
    }
    let dim = host.dimension();
    if use_power {
        let stored = crate::net::grid_power(dim, pos).map_or(0.0, |(e, _)| e);
        if stored < power {
            return worked;
        }
        crate::net::extract_power(dim, pos, power);
    }
    // Broken with the tool, its drops (rolled with that tool) into the network, the rest at the block.
    if !matches!(level.destroy_block(host, t, false, tool.as_ref(), None, false), Ok(Some(_))) {
        return worked;
    }
    for d in drops {
        let key = crate::cells::key_of(&*host, &d);
        let n = i64::from(d.count());
        let stored = crate::storage::insert(host, scope, None, &key, n);
        if stored < n
            && let Some(rest) = crate::cells::with_count(&d, (n - stored) as u32)
        {
            let _ = level.spawn_item(host, lo[0] + 0.5, lo[1] + 0.5, lo[2] + 0.5, rest, 10);
        }
    }
    debug(&format!("plane: broke {name} at {t:?} ({} enchantments, drops {dropped}, power {power:.2}, hardness {hardness})", enchants.len()));
    true
}

// ---- The formation plane (FormationPlanePart): a storage the network puts into, which uses items on the block in
// front of it (or throws them out, with Place Block off) and places fluids there, by its config (a storage bus's:
// filter, fuzzy and inverter cards).

/// A formation plane mounted for one storage call: what it would place or throw, done when it's closed.
pub(crate) struct Formation {
    pos: Pos,
    target: Pos,
    /// The block in front can be replaced (`BlockState.canBeReplaced`: air, plants, snow layers...).
    open: bool,
    /// Items whose use on the block in front placed nothing, while that block stays as it is.
    refused: std::collections::HashSet<crate::core::AeKey>,
    filter: crate::parts::BusFilter,
    /// Fewer than `formationPlaneEntityLimit` items lie in front.
    can_throw: bool,
    /// Settings.PLACE_BLOCK off: blocks are dropped as items.
    drop_items: bool,
    placed: Option<crate::core::AeKey>,
    /// The item used on the block in front (Place Block on): one taken, used by the plane's fake player at close.
    used: Option<crate::core::AeKey>,
    thrown: Vec<(crate::core::AeKey, i64)>,
    /// The UUID its fake player acts as (`owner_of`).
    owner: u128,
}

impl MeStorage for Formation {
    fn insert(&mut self, what: &crate::core::AeKey, amount: i64, mode: Actionable) -> i64 {
        if !self.filter.allows(what) || amount < 1 {
            return 0;
        }
        if what.key_type() == crate::core::KeyType::Fluids {
            // FluidPlacementStrategy.placeInWorld: a whole bucket a block, never thrown, no fluid with components, none
            // it failed to place while the block in front stays.
            if self.drop_items || amount < 1000 || !what.components().is_empty() || self.placed.is_some() || self.used.is_some() || self.refused.contains(what) {
                return 0;
            }
            if mode == Actionable::Modulate {
                self.placed = Some(what.clone());
            }
            return 1000;
        }
        // ItemPlacementStrategy.placeInWorld: nothing while the block in front can't be replaced.
        if !self.open {
            return 0;
        }
        if self.drop_items {
            // Place Block off: thrown, `min(amount, maxStackSize)` a call, while fewer than formationPlaneEntityLimit
            // entities are within 8 blocks.
            if !self.can_throw || !self.thrown.is_empty() {
                return 0;
            }
            let n = amount.min(crate::parts::max_stack_of(what));
            if mode == Actionable::Modulate {
                self.thrown.push((what.clone(), n));
            }
            return n;
        }
        // Place Block on: any item is used on the block in front (`item.useOn` by the plane's fake player), one a
        // call; an item whose use placed nothing there is refused until that block changes (Java's useOn returns 0).
        if self.used.is_some() || self.placed.is_some() || self.refused.contains(what) {
            return 0;
        }
        if mode == Actionable::Modulate {
            self.used = Some(what.clone());
        }
        1
    }
    fn extract(&mut self, _: &crate::core::AeKey, _: i64, _: Actionable) -> i64 {
        0
    }
    fn available_stacks(&self, _: &mut KeyCounter) {}
    fn is_preferred_for(&self, what: &crate::core::AeKey) -> bool {
        !self.filter.inverted && !self.filter.keys.is_empty() && self.filter.allows(what)
    }
    fn as_any(&mut self) -> &mut dyn std::any::Any {
        self
    }
}

/// The grid's active formation planes, as storages (with their priority).
pub(crate) fn open_formations(host: &mut dyn ServerHost, dim: &'static str, devices: &[(Pos, String)]) -> Vec<(i32, Formation)> {
    let Some(level) = here(&*host) else { return Vec::new() };
    let mut out = Vec::new();
    for (pos, block) in devices {
        if block != "ae2:formation_plane" || !crate::net::device_state(dim, *pos).2 {
            continue;
        }
        let (filter, priority) = crate::parts::filter_of(dim, *pos).unwrap_or_default();
        let f = facing_dir(crate::bus::prop(&*host, level, *pos, "facing").as_deref());
        let target = add(real(*pos), f);
        let open = level.block_state(&*host, target).and_then(|st| host.block_states().replaceable(st)).unwrap_or(false);
        // countEntitesAround: every entity in the block's box grown by 8.
        let lo = [f64::from(target[0]) - 8.0, f64::from(target[1]) - 8.0, f64::from(target[2]) - 8.0];
        let around = level.entities_in_owned(&*host, lo, [lo[0] + 17.0, lo[1] + 17.0, lo[2] + 17.0]).unwrap_or_default().len();
        let can_throw = (around as i64) < i64::from(crate::config::config().formation_plane_entity_limit);
        let refused = refused_at(&*host, level, dim, *pos, target);
        let nbt = crate::bus::nbt_at(&*host, level, *pos);
        let drop_items = nbt.as_ref().is_some_and(|n| nbt_i64(n, "drop_items") != 0);
        let owner = owner_of(nbt.as_ref());
        out.push((priority, Formation { pos: *pos, target, open, refused, filter, can_throw, drop_items, placed: None, used: None, thrown: Vec::new(), owner }));
    }
    out
}

/// The items each plane's use refused, with the block state in front they were refused at.
type Refusals = std::collections::HashMap<(&'static str, Pos), (Option<BlockState>, std::collections::HashSet<crate::core::AeKey>)>;
static REFUSED: std::sync::LazyLock<std::sync::Mutex<Refusals>> = std::sync::LazyLock::new(Default::default);

/// What the plane at `pos` refuses while the block in front is the one it refused them at.
fn refused_at(host: &dyn Host, level: LevelRef, dim: &'static str, pos: Pos, target: Pos) -> std::collections::HashSet<crate::core::AeKey> {
    let now = level.block_state(host, target);
    let mut m = REFUSED.lock().unwrap_or_else(|e| e.into_inner());
    match m.get(&(dim, pos)) {
        Some((at, keys)) if *at == now => keys.clone(),
        Some(_) => {
            m.remove(&(dim, pos));
            Default::default()
        }
        None => Default::default(),
    }
}

/// The plane at `pos` refuses `key` while the block in front is `at`.
fn refuse(dim: &'static str, pos: Pos, at: Option<BlockState>, key: &crate::core::AeKey) {
    let mut m = REFUSED.lock().unwrap_or_else(|e| e.into_inner());
    let e = m.entry((dim, pos)).or_insert_with(|| (at, Default::default()));
    if e.0 != at {
        *e = (at, Default::default());
    }
    e.1.insert(key.clone());
}

/// AE2's `FakePlayer.DEFAULT_UUID` (60C173A5-E1E6-4B87-85B1-272CE424521D): the fake player of a plane with no owner
/// (Platform.getFakePlayer with null). Every plane's fake player has the `[AE2]` profile name.
const FAKE_UUID: u128 = 0x60C1_73A5_E1E6_4B87_85B1_272C_E424_521D;

/// ItemPlacementStrategy.placeInWorld with Place Block on: the plane's fake player, at the plane and turned as
/// Platform.configurePlayer turns it, uses `stack` on the block in front as PlaneDirectionalPlaceContext describes the
/// click: the hit at that block's bottom centre on the face towards the plane, the nearest look DOWN (pitch 90), the
/// horizontal direction the plane's facing (NORTH for up and down). Whether the stack was used (it shrank or went).
fn use_on_front(host: &mut dyn ServerHost, level: LevelRef, owner: u128, at: Pos, step: Pos, target: Pos, stack: ItemStack) -> bool {
    let Some(fake) = host.fake_player(level, owner, "[AE2]") else { return false };
    let yaw = match step {
        [1, 0, 0] => -90.0,
        [-1, 0, 0] => 90.0,
        [0, 0, 1] => 0.0,
        _ => 180.0,
    };
    // The eye where the fake's standing body (1.8 tall, its eye 1.62 up) stays clear of the block in front.
    let (cx, cz) = (f64::from(at[0]) + 0.5, f64::from(at[2]) + 0.5);
    let eye_y = match step[1] {
        1 => f64::from(at[1]) + 0.8,
        -1 => f64::from(at[1]) + 1.62,
        _ => f64::from(at[1]) + 0.5 + 1.62,
    };
    let hit = BlockHit::new([f64::from(target[0]) + 0.5, f64::from(target[1]), f64::from(target[2]) + 0.5], [-step[0], -step[1], -step[2]], false);
    let before = stack.clone();
    let setup = PlayerActionSetup::new(Some(stack), [cx, eye_y, cz], yaw, 90.0, false);
    match fake.perform_action_scoped(host, PlayerAction::UseOn { hand: Hand::Main, pos: target, hit }, setup) {
        // `maxStorage - is.getCount()`: what is left in the hand afterwards is put away (setItemInHand EMPTY).
        Ok(r) => r.held.is_none_or(|h| h != before),
        Err(_) => false,
    }
}

/// A closed formation plane: the block (or fluid) it took goes in front, the items it took are thrown out.
pub(crate) fn close_formation(host: &mut dyn ServerHost, f: Formation) {
    let Some(level) = here(&*host) else { return };
    // FluidPlacementStrategy: BucketItem.emptyContents (`level_place_fluid`): the source into air or a block it
    // replaces, into a block that takes it (waterlogging), or hissing away where water evaporates. Not where the same
    // fluid's source already is (canPlace). A fluid it can't place goes back and is refused while the block stays.
    if let Some(key) = &f.placed {
        let before = level.block_state(&*host, f.target);
        let same = host.fluid_key(key.id()).is_some_and(|k| {
            let states = host.block_states();
            before.and_then(|st| st.fluid_state(&states)).is_some_and(|fs| fs.fluid == k && host.fluid_states().legacy_block(fs) == before)
        });
        let placed = !same
            && host.fluid_key(key.id()).is_some_and(|k| matches!(host.transaction(|host, tx| level.place_fluid(host, f.target, k, None, false, tx).map_err(|_| ())), Ok(true)));
        if !placed {
            refuse(host.dimension(), f.pos, before, key);
            give_back(host.dimension(), f.pos, key.clone(), 1000);
        }
    }
    if let Some(key) = &f.used
        && let Some(stack) = crate::cells::stack_of(&*host, key, 1)
    {
        let at = real(f.pos);
        let step = [f.target[0] - at[0], f.target[1] - at[1], f.target[2] - at[2]];
        let before = level.block_state(&*host, f.target);
        if !use_on_front(host, level, f.owner, at, step, f.target, stack) {
            // Nothing was placed: refused while that block stays, and the item goes back to the network.
            refuse(host.dimension(), f.pos, before, key);
            give_back(host.dimension(), f.pos, key.clone(), 1);
        }
    }
    // ItemPlacementStrategy.spawnItemEntity: from the plane's own block, just past its face along its facing (0.525 and
    // half the item's width), anywhere across it the item fits (RANDOM_OFFSET), on the floor of a sideways face (an up
    // face's item at the next block's floor, a down face's under the plane), moving 0.1 a tick outward; no pickup delay.
    let at = real(f.pos);
    let step = [f.target[0] - at[0], f.target[1] - at[1], f.target[2] - at[2]];
    // EntityType.ITEM's size: 0.25 by 0.25.
    let (width, height) = (0.25f64, 0.25f64);
    let across = (1.0 - width).max(0.0);
    let up = (1.0 - height).max(0.0);
    for (key, n) in f.thrown {
        let Some(stack) = crate::cells::stack_of(&*host, &key, n as u32) else { continue };
        let along = |s: i32| f64::from(s) * (0.525 + width / 2.0);
        let ox = if step[0] == 0 { crate::world::rand() * across - across / 2.0 } else { along(step[0]) };
        let oz = if step[2] == 0 { crate::world::rand() * across - across / 2.0 } else { along(step[2]) };
        let oy = if step[1] == 0 { crate::world::rand() * up } else { f64::from(step[1]) + if step[1] == -1 { 1.0 - height } else { 0.0 } };
        let x = f64::from(at[0]) + 0.5 + ox;
        let y = f64::from(at[1]) + oy;
        let z = f64::from(at[2]) + 0.5 + oz;
        let motion = [f64::from(step[0]) * 0.1, f64::from(step[1]) * 0.1, f64::from(step[2]) * 0.1];
        let _ = level.spawn_item_with_motion(host, x, y, z, stack, motion, 0);
    }
}

/// Items a plane took for a use that placed nothing, put back into its network at its next tick (not while the
/// storage call that took them is still closing).
static GIVE_BACK: std::sync::LazyLock<std::sync::Mutex<Vec<(&'static str, Pos, crate::core::AeKey, i64)>>> = std::sync::LazyLock::new(Default::default);

fn give_back(dim: &'static str, pos: Pos, key: crate::core::AeKey, amount: i64) {
    GIVE_BACK.lock().unwrap_or_else(|e| e.into_inner()).push((dim, pos, key, amount));
}

/// The formation plane's tick: what it took back into its network (Java's placeInWorld answered 0 and never took it);
/// an item that doesn't fit is dropped at the plane, a fluid that doesn't fit is kept for the next tick.
pub(crate) fn formation_tick(host: &mut dyn ServerHost, pos: Pos) {
    let dim = host.dimension();
    let mine: Vec<(crate::core::AeKey, i64)> = {
        let mut q = GIVE_BACK.lock().unwrap_or_else(|e| e.into_inner());
        if q.is_empty() {
            return;
        }
        let (mine, rest): (Vec<_>, Vec<_>) = std::mem::take(&mut *q).into_iter().partition(|(d, p, _, _)| *d == dim && *p == pos);
        *q = rest;
        mine.into_iter().map(|(_, _, k, n)| (k, n)).collect()
    };
    for (key, n) in mine {
        let left = n - crate::storage::insert(host, Scope::Grid(pos), None, &key, n);
        if left <= 0 {
            continue;
        }
        if key.key_type() == crate::core::KeyType::Fluids {
            give_back(dim, pos, key, left);
        } else if let Some(level) = here(&*host)
            && let Some(stack) = crate::cells::stack_of(&*host, &key, left as u32)
        {
            let at = real(pos);
            let _ = level.spawn_item(host, f64::from(at[0]) + 0.5, f64::from(at[1]) + 0.5, f64::from(at[2]) + 0.5, stack, 10);
        }
    }
}
