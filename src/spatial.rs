//! AE2's spatial storage dimension (SpatialStorageDimensionIds, SpatialStorageChunkGenerator, SpatialStoragePlot,
//! SpatialStorageHelper): a real level `ae2:spatial_storage`, solid matrix frame from y 0 to 255 as Java's generator
//! makes it, with one plot carved out for each spatial cell. A transition swaps the pylons' volume with the cell's
//! plot, blocks, block entities and entities (players included), both ways, as Java does.
//!
//! This replaces the upstream port's walled plots in a far band of the End (no mod levels on upstream Horizon).

use crate::util::*;
use mod_api::*;

pub(crate) const DIMENSION: &str = "ae2:spatial_storage";
/// Plots sit on a grid of this step (Java: a plot is at most 128 on a side; the rest is solid frame between them).
const PLOT_STEP: i32 = 512;
const PLOT_ROW: i32 = 128;
/// Plots start at this height in the 0..256 level.
const PLOT_Y: i32 = 64;

/// SpatialStorageChunkGenerator.fillChunk: every block from y 0 to 255 is matrix frame.
pub(crate) struct MatrixFill {
    frame: BlockKey,
}

impl ChunkGenerator for MatrixFill {
    fn build_terrain(&self, chunk: &mut dyn ChunkAccess) {
        let frame = chunk.state(self.frame);
        let [x, z] = [chunk.pos().x * 16, chunk.pos().z * 16];
        for y in 0..256 {
            for dx in 0..16 {
                for dz in 0..16 {
                    chunk.set_block([x + dx, y, z + dz], frame);
                }
            }
        }
    }
}

/// `data/ae2/dimension_type/spatial_storage.json` and the biome `ae2:spatial_storage`, as settings.
pub(crate) fn register(r: &mut dyn Registrar) {
    let frame = r.block_key("ae2:matrix_frame");
    r.register_chunk_generator("spatial_storage", MatrixFill { frame });
    r.register_dimension(
        "spatial_storage",
        DimensionSettings {
            min_y: 0,
            height: 256,
            logical_height: 256,
            has_skylight: false,
            has_ceiling: false,
            generator: "ae2:spatial_storage".into(),
            biome: "ae2:spatial_storage".into(),
            has_fixed_time: true,
            ambient_light: 1.0,
            monster_spawn_light_level: (0, 0),
            monster_spawn_block_light_limit: 0,
            respawn_anchor_works: false,
            can_start_raid: false,
            nether_portal_spawns_piglin: false,
            piglins_zombify: false,
            bed_can_sleep: "never".into(),
            bed_can_set_spawn: "never".into(),
            sky_color: Some("#111111".into()),
            fog_color: Some("#000000".into()),
            day_cycle: "none".into(),
            ..Default::default()
        },
    );
}

/// SpatialStoragePlot.getOrigin: the plot's lowest corner in the spatial level.
pub(crate) fn plot_origin(plot: i32) -> Pos {
    let i = plot.max(1) - 1;
    [(i % PLOT_ROW) * PLOT_STEP + 8, PLOT_Y, (i / PLOT_ROW) * PLOT_STEP + 8]
}

/// SpatialStoragePlotManager.allocatePlot: the next plot id, kept with the world (`data/ae2_spatial_plots.txt`).
pub(crate) fn next_plot(host: &dyn ServerHost) -> i32 {
    let Some(dir) = host.world_dir() else { return 1 };
    let file = dir.join("data").join("ae2_spatial_plots.txt");
    let last = std::fs::read_to_string(&file).ok().and_then(|s| s.trim().parse::<i32>().ok()).unwrap_or(0);
    let _ = std::fs::create_dir_all(dir.join("data"));
    let _ = std::fs::write(&file, (last + 1).to_string());
    last + 1
}

/// polish: the last plot id given out (0 for none), for `/ae2 spatial`.
pub(crate) fn last_plot(host: &dyn ServerHost) -> i32 {
    let Some(dir) = host.world_dir() else { return 0 };
    std::fs::read_to_string(dir.join("data").join("ae2_spatial_plots.txt")).ok().and_then(|s| s.trim().parse::<i32>().ok()).unwrap_or(0)
}

/// One block of a volume, as read before the swap.
#[derive(Clone)]
struct Taken {
    state: BlockState,
    data: Option<Compound>,
}

/// The positions of the box at `lo` of `size`, in the order a volume's blocks are kept.
fn volume(lo: Pos, size: [i32; 3]) -> impl Iterator<Item = Pos> {
    (0..size[0]).flat_map(move |x| (0..size[1]).flat_map(move |y| (0..size[2]).map(move |z| [lo[0] + x, lo[1] + y, lo[2] + z])))
}

/// The CachedPlane of a volume: every block's state and its block entity's data. None if any block can't be read (a
/// chunk not loaded): nothing may be lost, so there is no transition then.
fn read_volume(host: &dyn Host, level: LevelRef, lo: Pos, size: [i32; 3]) -> Option<Vec<Taken>> {
    volume(lo, size)
        .map(|at| {
            let state = level.block_state(host, at)?;
            let data = host.block_entity(level, at).and_then(|be| be.data(host));
            Some(Taken { state, data })
        })
        .collect()
}

/// CachedPlane.swap: a block that is the matrix frame moves as air.
fn unframed<T: PartialEq>(state: T, frame: T, air: T) -> T {
    if state == frame { air } else { state }
}

/// CachedPlane.swap's block half: `blocks`' states written into the volume (with `unframe`, the matrix frame as air),
/// no drops, no container spill, no neighbour told, as Java writes chunk sections. Works in a parked level too.
/// False if any write was refused.
fn write_states(host: &mut dyn ServerHost, level: LevelRef, lo: Pos, size: [i32; 3], blocks: &[Taken], unframe: Option<(BlockState, BlockState)>) -> bool {
    let flags = BlockUpdateFlags::CLIENTS | BlockUpdateFlags::SKIP_BLOCK_ENTITY_SIDE_EFFECTS | BlockUpdateFlags::SUPPRESS_DROPS | BlockUpdateFlags::KNOWN_SHAPE;
    let mut ok = true;
    for (at, t) in volume(lo, size).zip(blocks) {
        let state = unframe.map_or(t.state, |(frame, air)| unframed(t.state, frame, air));
        ok &= level.set_block(host, at, state, flags).is_ok();
    }
    ok
}

/// The block entities' data of `blocks` at their places in the volume at `lo` (CachedPlane.addBlockEntity's
/// completeMove).
fn moved_data(lo: Pos, size: [i32; 3], blocks: &[Taken]) -> Vec<(Pos, Compound)> {
    volume(lo, size).zip(blocks).filter_map(|(at, t)| Some((at, t.data.clone()?))).collect()
}

/// Puts moved block entity data in place. Only in the level in place: Sunrise refuses a block entity write in a
/// parked level (`BlockEntityRef::replace_data`).
fn write_data(host: &mut dyn ServerHost, level: LevelRef, data: &[(Pos, Compound)]) {
    for (at, d) in data {
        if let Some(be) = host.block_entity(level, *at) {
            let _ = be.replace_data(host, d.clone());
        }
    }
}

/// SpatialStorageHelper.transverseEdges: the positions Java visits on the faces of the box from `min` to `max`, in
/// its order (its loops stop before `max`, so they leave out some of the far edges, as Java's do).
fn transverse_edges(min: Pos, max: Pos) -> Vec<Pos> {
    let mut out = Vec::new();
    for y in min[1]..max[1] {
        for z in min[2]..max[2] {
            out.push([min[0], y, z]);
            out.push([max[0], y, z]);
        }
    }
    for x in min[0]..max[0] {
        for z in min[2]..max[2] {
            out.push([x, min[1], z]);
            out.push([x, max[1], z]);
        }
    }
    for x in min[0]..max[0] {
        for y in min[1]..max[1] {
            out.push([x, y, min[2]]);
            out.push([x, y, max[2]]);
        }
    }
    out
}

/// SpatialStorageHelper.TelDestination: an entity at `p` in the box at `from` goes to the same place in the box at
/// `to` (both of `size`), kept half a block inside that box.
fn tel_destination(p: [f64; 3], from: Pos, to: Pos, size: [i32; 3]) -> [f64; 3] {
    std::array::from_fn(|i| {
        let min = f64::from(to[i]);
        let max = min + f64::from(size[i]);
        (p[i] + f64::from(to[i] - from[i])).max(min + 0.5).min(max - 0.5)
    })
}

/// The entities in the box at `lo` of `size`, with where they are.
fn entities_inside(host: &dyn Host, level: LevelRef, lo: Pos, size: [i32; 3]) -> Vec<(EntityRef, [f64; 3])> {
    let min = [f64::from(lo[0]), f64::from(lo[1]), f64::from(lo[2])];
    let max = [min[0] + f64::from(size[0]), min[1] + f64::from(size[1]), min[2] + f64::from(size[2])];
    let inside = |p: [f64; 3]| (0..3).all(|i| p[i] >= min[i] && p[i] < max[i]);
    // Players by the level's own list too (a player is the one to go for sure).
    let mut all = level.entities_in_owned(host, min, max).unwrap_or_default();
    for p in level.online_players_owned(host).unwrap_or_default() {
        let e = p.entity();
        if !all.contains(&e) {
            all.push(e);
        }
    }
    all.into_iter().filter_map(|e| Some((e, e.position(host)?))).filter(|(_, p)| inside(*p)).collect()
}

/// SpatialStorageHelper.teleportEntity for each of `ents`: from the box at `from` to the box at `to` in `dim`.
fn send(host: &mut dyn ServerHost, ents: Vec<(EntityRef, [f64; 3])>, dim: &str, from: Pos, to: Pos, size: [i32; 3]) {
    for (e, p) in ents {
        let ok = e.teleport_to_level(host, dim, tel_destination(p, from, to, size), None);
        crate::util::debug(&format!("spatial: entity {:?} to {dim}: {ok}", e.kind(&*host)));
    }
}

// ---- The spatial IO port (SpatialIOPortBlockEntity): a redstone pulse swaps the pylons' volume with the cell's plot.

/// A spatial cell's largest side.
pub(crate) fn cell_limit(item: &str) -> Option<i32> {
    match item {
        "ae2:spatial_storage_cell_2" => Some(2),
        "ae2:spatial_storage_cell_16" => Some(16),
        "ae2:spatial_storage_cell_128" => Some(128),
        _ => None,
    }
}

/// The volume the grid's pylons span, contracted by one on each side (SpatialPylonCluster's bounds, inside).
pub(crate) fn region(dim: &'static str, pos: Pos) -> Option<(Pos, Pos, usize)> {
    let pylons: Vec<Pos> = crate::net::grid_devices(dim, pos, true)?.into_iter().filter(|(_, b)| b == "ae2:spatial_pylon").map(|(p, _)| p).collect();
    if pylons.len() < 2 {
        return None;
    }
    let mut lo = pylons[0];
    let mut hi = pylons[0];
    for p in &pylons {
        for i in 0..3 {
            lo[i] = lo[i].min(p[i]);
            hi[i] = hi[i].max(p[i]);
        }
    }
    let inner = ([lo[0] + 1, lo[1] + 1, lo[2] + 1], [hi[0] - 1, hi[1] - 1, hi[2] - 1]);
    (0..3).all(|i| inner.1[i] >= inner.0[i]).then_some((inner.0, inner.1, pylons.len()))
}

/// SpatialPylonService.updateStatus: a transition's AE, from the volume and how well the pylons cover it.
fn power_needed(lo: Pos, hi: Pos, pylons: usize) -> f64 {
    let (x, y, z) = (f64::from(hi[0] - lo[0] + 1), f64::from(hi[1] - lo[1] + 1), f64::from(hi[2] - lo[2] + 1));
    let wanted = ((x * z + x * y + y * z) * 3.0 / 8.0).floor().max(6.0);
    let efficiency = (pylons as f64 / wanted).clamp(0.0, 1.0);
    // AEConfig spatialPowerMultiplier (1250), spatialPowerExponent (1.35).
    let cfg = crate::config::config();
    (x * y * z * cfg.spatial_power_multiplier).powf(1.0 + (cfg.spatial_power_exponent - 1.0) * (1.0 - efficiency)).floor()
}

/// What is left of a transition for the spatial level's own tick: the moved block entities' data in the plot, and
/// the plot's entities sent to the volume. Sunrise writes a parked level's blocks but not its block entities' data,
/// and can neither list nor move a parked level's entities (players aside), so these wait for that level to be in
/// place: later in the same server tick, as the spatial level opens after the source's (levels tick in their
/// creation order).
struct PlotSide {
    src: &'static str,
    lo: Pos,
    size: [i32; 3],
    plot: i32,
    data: Vec<(Pos, Compound)>,
    /// The UUIDs of what went from the volume to the plot (a moved entity is a new handle there): never sent back.
    came: Vec<u128>,
}

/// Ports with a rising redstone edge (level, port, ticks waited for the plot), and transitions' plot halves.
static PENDING: std::sync::Mutex<Vec<(&'static str, Pos, u32)>> = std::sync::Mutex::new(Vec::new());
static PLOT_SIDES: std::sync::Mutex<Vec<PlotSide>> = std::sync::Mutex::new(Vec::new());

/// The port's tick: a rising redstone edge (it remembers the last signal as `rs`) queues a transition for the end of
/// the level's tick (a block entity is out of the world during its own tick).
pub(crate) fn port_tick(host: &mut dyn ServerHost, pos: Pos, fields: &mut Fields) {
    let Some(level) = here(&*host) else { return };
    let signal = level.has_neighbor_signal(&*host, pos);
    let was = nbt_i64(&fields.nbt, "rs") != 0;
    if signal != was {
        set_nbt_i64(&mut fields.nbt, "rs", i64::from(signal));
    }
    if signal && !was {
        PENDING.lock().unwrap_or_else(|e| e.into_inner()).push((host.dimension(), pos, 0));
    }
}

pub(crate) fn level_tick(host: &mut dyn ServerHost, level: LevelRef) {
    let dim = host.dimension();
    let ports: Vec<(Pos, u32)> = {
        let mut p = PENDING.lock().unwrap_or_else(|e| e.into_inner());
        let mine = p.iter().filter(|(d, _, _)| *d == dim).map(|(_, q, w)| (*q, *w)).collect();
        p.retain(|(d, _, _)| *d != dim);
        mine
    };
    for (pos, waited) in ports {
        // The plot's level and chunks first: the fork opens a mod level when it is first named, so a transition waits
        // (at most 5 s) for them, where Java's spatial level is always there.
        if start(host, level, dim, pos) && waited < 100 {
            PENDING.lock().unwrap_or_else(|e| e.into_inner()).push((dim, pos, waited + 1));
        }
    }
    if dim == DIMENSION {
        let sides = std::mem::take(&mut *PLOT_SIDES.lock().unwrap_or_else(|e| e.into_inner()));
        for side in sides {
            finish_in_plot(host, level, side);
        }
    }
}

/// A port's pulse: SpatialIOPortBlockEntity.transition and SpatialStorageCellItem.doSpatialTransition's checks, then
/// the swap; with success, the power taken and the cell moved to the output slot. True: wait for the plot.
fn start(host: &mut dyn ServerHost, level: LevelRef, dim: &'static str, pos: Pos) -> bool {
    let (_, _, active) = crate::net::device_state(dim, pos);
    if !active || dim == DIMENSION {
        return false;
    }
    let Some(be) = host.block_entity(level, pos) else { return false };
    let Ok(Some(mut cell)) = be.item_slot(&*host, 0) else { return false };
    if !matches!(be.item_slot(&*host, 1), Ok(None)) {
        return false;
    }
    let Some(limit) = cell_limit(crate::cells::sid(&cell)) else { return false };
    let Some((lo, hi, pylons)) = region(dim, pos) else { return false };
    let size = [hi[0] - lo[0] + 1, hi[1] - lo[1] + 1, hi[2] - lo[2] + 1];
    if size.iter().any(|s| *s > limit) {
        return false;
    }
    // A used cell keeps its size (SpatialStorageCellItem: it can't be reformatted).
    let data = crate::cells::custom_data(&cell).cloned().unwrap_or_default();
    if let Some(Tag::IntArray(s)) = data.get(&java("ae2:spatial_size"))
        && s.as_slice() != size.as_slice()
    {
        return false;
    }
    // It runs only with all the power it needs at hand.
    let need = power_needed(lo, hi, pylons);
    if crate::net::grid_power(dim, pos).is_none_or(|(e, _)| e < need) {
        return false;
    }
    let plot = match data.get(&java("ae2:plot_id")) {
        Some(Tag::Int(p)) => *p,
        _ => {
            let p = next_plot(&*host);
            // Allocated at once, so a waiting transition keeps its plot.
            crate::cells::edit_custom_data(&mut cell, |d| {
                d.insert(java("ae2:plot_id"), Tag::Int(p));
            });
            let c = cell.clone();
            let _ = host.transaction(|host, tx| be.set_item_slot(host, tx, 0, Some(c)).map_err(|_| ()));
            p
        }
    };
    if !plot_ready(host, plot_origin(plot), size) {
        return true;
    }
    if !swap(host, level, dim, lo, size, plot) {
        return false;
    }
    crate::net::extract_power(dim, pos, need);
    crate::cells::edit_custom_data(&mut cell, |d| {
        d.insert(java("ae2:spatial_size"), Tag::IntArray(size.to_vec()));
    });
    let _ = host.transaction(|host, tx| {
        be.set_item_slot(host, tx, 0, None).map_err(|_| ())?;
        be.set_item_slot(host, tx, 1, Some(cell)).map_err(|_| ())?;
        Ok::<(), ()>(())
    });
    false
}

/// SpatialStorageHelper.swapRegions, in the source level's tick, in Java's order: the plot's shell made matrix frame,
/// both volumes read, their blocks swapped (the plot's in the parked spatial level), the plot's block entities' data
/// put in the volume, and the volume's entities sent to the plot. The rest (the volume's block entities' data in the
/// plot, the plot's entities to the volume) follows in the spatial level's tick of the same server tick
/// ([`PlotSide`]). False, with nothing swapped, if a volume can't be read whole or the plot refuses a block.
fn swap(host: &mut dyn ServerHost, level: LevelRef, dim: &'static str, lo: Pos, size: [i32; 3], plot: i32) -> bool {
    let Some(store) = host.level(DIMENSION) else { return false };
    let (Some(frame), Some(air)) = (host.block_state_id("ae2:matrix_frame"), host.block_state_id("minecraft:air")) else { return false };
    let o = plot_origin(plot);
    // WrapInMatrixFrame (setBlockAndUpdate) on the plot's shell.
    for at in transverse_edges([o[0] - 1, o[1] - 1, o[2] - 1], [o[0] + size[0], o[1] + size[1], o[2] + size[2]]) {
        let _ = store.set_block(host, at, frame, BlockUpdateFlags::NEIGHBORS | BlockUpdateFlags::CLIENTS);
    }
    // The two CachedPlanes (the plot's first, as Java makes it first).
    let (Some(b), Some(a)) = (read_volume(&*host, store, o, size), read_volume(&*host, level, lo, size)) else { return false };
    // CachedPlane.swap: the block states both ways, the matrix frame (a new plot is solid frame) moving as air.
    let unframe = Some((frame, air));
    if !write_states(host, store, o, size, &a, unframe) {
        // Nothing may be lost: the plot is put back as it was.
        write_states(host, store, o, size, &b, None);
        return false;
    }
    if !write_states(host, level, lo, size, &b, unframe) {
        crate::util::debug(&format!("spatial: a block of the volume at {lo:?} in {dim} refused its write"));
    }
    // The block entities: the volume's to the plot (in its level's tick), the plot's to the volume now.
    let to_plot = moved_data(o, size, &a);
    write_data(host, level, &moved_data(lo, size, &b));
    // The volume's entities to the plot (Java sends the plot's first; they can only go in the spatial level's tick).
    let ents = entities_inside(&*host, level, lo, size);
    let came: Vec<u128> = ents.iter().filter_map(|(e, _)| e.uuid(host)).collect();
    send(host, ents, DIMENSION, lo, o, size);
    PLOT_SIDES.lock().unwrap_or_else(|e| e.into_inner()).push(PlotSide { src: dim, lo, size, plot, data: to_plot, came });
    true
}

/// The plot's half of a transition, in the spatial level's tick: the volume's block entities' data put in the plot,
/// and the plot's own entities (not those that just came) sent to the volume.
fn finish_in_plot(host: &mut dyn ServerHost, level: LevelRef, side: PlotSide) {
    write_data(host, level, &side.data);
    let o = plot_origin(side.plot);
    let mut back = Vec::new();
    for (e, p) in entities_inside(&*host, level, o, side.size) {
        if e.uuid(host).is_none_or(|u| !side.came.contains(&u)) {
            back.push((e, p));
        }
    }
    send(host, back, side.src, o, side.lo, side.size);
    // polish: the Spatial Explorer advancement for the players near.
    crate::advancements::due(side.src, side.lo, crate::advancements::SPATIAL);
}

/// The plot's chunks forced in the spatial level (which opens with the command), and whether they are loaded.
fn plot_ready(host: &mut dyn ServerHost, o: Pos, size: [i32; 3]) -> bool {
    let (x2, z2) = (o[0] + size[0], o[2] + size[2]);
    host.commands().run_command(&format!("execute in {DIMENSION} run forceload add {} {} {} {}", o[0] - 1, o[2] - 1, x2, z2));
    let Some(store) = host.level(DIMENSION) else { return false };
    [[o[0], o[1], o[2]], [x2 - 1, o[1], z2 - 1]].iter().all(|p| store.is_loaded(&*host, *p))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn volume_order() {
        let v: Vec<Pos> = volume([10, 64, -3], [2, 1, 2]).collect();
        assert_eq!(v, vec![[10, 64, -3], [10, 64, -2], [11, 64, -3], [11, 64, -2]]);
        assert_eq!(volume([0, 0, 0], [3, 4, 5]).count(), 60);
    }

    #[test]
    fn matrix_frame_moves_as_air() {
        assert_eq!(unframed(7, 7, 0), 0);
        assert_eq!(unframed(5, 7, 0), 5);
    }

    #[test]
    fn transverse_edges_as_java() {
        // swapRegions wraps a 1x1x1 plot at o: transverseEdges(o - 1, o + 1).
        let e = transverse_edges([-1, 63, -1], [1, 65, 1]);
        assert_eq!(e.len(), 3 * 2 * 2 * 2);
        assert_eq!(&e[..4], &[[-1, 63, -1], [1, 63, -1], [-1, 63, 0], [1, 63, 0]]);
        // The six faces of the plot's own block are all there; the far corner line is left out, as in Java.
        for p in [[-1, 64, 0], [1, 64, 0], [0, 63, 0], [0, 65, 0], [0, 64, -1], [0, 64, 1]] {
            assert!(e.contains(&p), "{p:?}");
        }
        assert!(!e.contains(&[1, 65, 1]));
    }

    #[test]
    fn tel_destination_kept_inside() {
        let (from, to, size) = ([100, 70, 100], [8, 64, 8], [3, 2, 3]);
        assert_eq!(tel_destination([101.5, 70.0, 102.25], from, to, size), [9.5, 64.5, 10.25]);
        // Out of the box on each side: half a block inside the destination box.
        assert_eq!(tel_destination([99.0, 75.0, 103.0], from, to, size), [8.5, 65.5, 10.5]);
        // A 1-wide box has one place on that axis.
        assert_eq!(tel_destination([0.2, 0.0, 0.0], [0, 0, 0], [8, 64, 8], [1, 1, 1]), [8.5, 64.5, 8.5]);
    }
}
