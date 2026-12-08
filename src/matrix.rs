//! The assembler matrix (ExtendedAE's `TileAssemblerMatrix*`): shared types and the client view store.
//!
//! This is the seam skeleton (lane eae3c-seam); eae3c-core-matrix fills the stubs below. Formation is `net`'s
//! (`net::matrix_of`), pace and jobs are `autocraft`'s, the shape rule is the addon's (`hosts::MatrixRule`).

use crate::api::Pos;
use crate::api::hosts::MatrixRule;
use crate::api::menu::{MatrixView, PatternClick};
use crate::autocraft::ENC;
use mod_api::*;
use std::sync::Mutex;

/// A formed matrix, as `net` worked it out at the last rebuild.
pub(crate) struct Matrix {
    pub(crate) min: Pos,
    pub(crate) max: Pos,
    /// Every member, sorted.
    pub(crate) members: Vec<Pos>,
    /// Pattern cores and their slots, sorted by position.
    pub(crate) patterns: Vec<(Pos, usize)>,
    /// Craft cores and their threads, sorted by position.
    pub(crate) crafters: Vec<(Pos, usize)>,
    /// The raw count of speed cores (the rule caps it).
    pub(crate) speed_cores: usize,
    pub(crate) rule: &'static dyn MatrixRule,
}

impl Matrix {
    /// AE2 acceleration cards and the pace multiplier the rule gives this many speed cores.
    pub(crate) fn pace(&self) -> (usize, u32) {
        self.rule.pace(self.speed_cores)
    }
}

/// Server to client: the open assembler matrix (core slots, running jobs, show setting).
pub(crate) const NET_MTX: &str = "ae2:mtx";
/// The menu's cancel button (stop every craft core) and its show-in-pattern-access-terminal toggle.
pub(crate) const BTN_CANCEL: i32 = ENC | 80;
pub(crate) const BTN_SHOW: i32 = ENC | 81;
/// A pattern core slot click: `MTX_SLOT + (core << 8 | slot << 2 | click)`, as `access_term::slot_button`.
pub(crate) const MTX_SLOT: i32 = ENC | (1 << 24);

/// The most pattern cores a menu addresses (the longest edge cap, 17, leaves 15³ interior blocks).
pub(crate) const MAX_CORES: usize = 1 << 16;

/// The button of a slot click: `MTX_SLOT + (core << 8 | slot << 2 | click)`.
pub(crate) fn slot_button(core: usize, slot: usize, click: PatternClick) -> i32 {
    debug_assert!(core < MAX_CORES && slot < 64);
    MTX_SLOT + (((core as i32) << 8) | ((slot as i32) << 2) | click as i32)
}

/// `slot_button` back; None outside the slot range.
pub(crate) fn button_slot(id: i32) -> Option<(usize, usize, PatternClick)> {
    let n = id.checked_sub(MTX_SLOT).filter(|n| (0..(MAX_CORES as i32) << 8).contains(n))?;
    let click = [PatternClick::Pickup, PatternClick::Split, PatternClick::Shift, PatternClick::Duplicate][(n & 3) as usize];
    Some(((n >> 8) as usize, ((n >> 2) & 63) as usize, click))
}

/// Crafting-type pattern items (IMolecularAssemblerSupportedPattern): not processing, not a processing extension.
pub(crate) fn assembler_pattern(item: &str) -> bool {
    match item {
        "ae2:crafting_pattern" | "ae2:smithing_table_pattern" | "ae2:stonecutting_pattern" => true,
        "ae2:processing_pattern" => false,
        _ => crate::api::hosts::pattern_item(item) == Some(false),
    }
}

// ---- Stubs (eae3c-core-matrix): until then no block is a matrix block, so none is asked.

/// The slots of a matrix block's container (`Mod::container_of`).
pub(crate) fn container_of(_block: &str) -> Option<ModContainer> {
    None
}

/// The insert-only item capability over all of a formed matrix's pattern core slots.
pub(crate) fn items(_host: &mut dyn ServerHost, _at: BlockSide) -> Option<Box<dyn ResourceHandler<ItemResource>>> {
    None
}

/// The text streamed on `NET_MTX` to a player with the matrix open at `pos`.
pub(crate) fn view(_host: &mut dyn ServerHost, _level: LevelRef, _dim: &'static str, _player: u128, _pos: Pos) -> String {
    "#off".to_owned()
}

/// A button on the open matrix menu (the caller checked the player's menu and the rate).
pub(crate) fn button(_host: &mut dyn ServerHost, _player: u128, _pos: Pos, _id: i32, _fields: &mut crate::util::Fields, _carried: &mut Option<ItemStack>) {}

/// The player's tick: their shift-clicks on core slots.
pub(crate) fn player_tick(_host: &mut dyn ServerHost, _player: u128) {}

static CLIENT: Mutex<Option<MatrixView>> = Mutex::new(None);

/// The server's `NET_MTX` (see `view`).
pub(crate) fn from_server(_text: &str) {}

/// The matrix as the server last streamed it; None before any.
pub(crate) fn client_view() -> Option<MatrixView> {
    CLIENT.lock().unwrap_or_else(|e| e.into_inner()).clone()
}

pub(crate) fn client_forget() {
    *CLIENT.lock().unwrap_or_else(|e| e.into_inner()) = None;
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn assembler_patterns_are_the_crafting_types() {
        for item in ["ae2:crafting_pattern", "ae2:smithing_table_pattern", "ae2:stonecutting_pattern"] {
            assert!(assembler_pattern(item), "{item}");
        }
        for item in ["ae2:processing_pattern", "minecraft:stick", "unreg:pattern"] {
            assert!(!assembler_pattern(item), "{item}");
        }
    }

    #[test]
    fn button_ids_are_apart() {
        assert_ne!(BTN_CANCEL, BTN_SHOW);
        let priority = crate::autocraft::PP_PRIORITY..crate::autocraft::PP_PRIORITY + 8;
        assert!(!priority.contains(&BTN_CANCEL) && !priority.contains(&BTN_SHOW));
        assert!(MTX_SLOT > crate::autocraft::PAT_SLOT + (1 << 18));
    }

    #[test]
    fn slot_buttons_round_trip() {
        for (core, slot, click) in [(0, 0, PatternClick::Pickup), (124, 35, PatternClick::Duplicate), (3374, 63, PatternClick::Shift)] {
            assert_eq!(button_slot(slot_button(core, slot, click)), Some((core, slot, click)));
        }
        assert_eq!(button_slot(BTN_CANCEL), None);
        assert_eq!(button_slot(crate::autocraft::PAT_SLOT), None);
        assert!(slot_button(MAX_CORES - 1, 63, PatternClick::Duplicate) < ENC + (1 << 25));
    }

    #[test]
    fn no_view_before_the_server_sends_one() {
        client_forget();
        assert!(client_view().is_none());
    }
}
