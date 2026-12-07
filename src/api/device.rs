//! A full grid device node another mod's block is (lane s0-seam-storage; docs/addon-api.md, seam 5).
//!
//! `report_external_node` (above, Joeypc6's) joins a cable-like node: it carries channels and needs none. A device
//! node is what an addon machine is to AE2 (ME Requester's requester block, an ExtendedAE device without its own AE2
//! host): it takes one channel when `requires_channel` (GridFlags.REQUIRE_CHANNEL), draws its idle power, and is
//! active only with its channel and power. As with an external node, the block reports it every server tick; it joins
//! at the next rebuild and leaves 40 ticks after its last report, or at once on `remove_device_node`. A device node
//! carries no channels through itself (it ends a path, as AE2's devices do).
//!
//! The device then reaches its grid's storage, energy and crafting by its own position through `storage` and
//! `crafting`.
//!
//! Mirrors: `appeng.api.networking.GridHelper.createManagedNode`, `appeng.api.networking.IManagedGridNode`
//! (setFlags, setIdlePowerUsage, setOwningPlayer, setExposedOnSides, isActive, isPowered),
//! `appeng.api.networking.GridFlags.REQUIRE_CHANNEL`.

use super::{storage::GridStatus, Pos};
use mod_api::{Host, ServerHost};

/// A device node: AE2 builds the node from this each rebuild.
#[derive(Clone, Copy, Debug, PartialEq)]
#[non_exhaustive]
pub struct DeviceNode {
    /// The sides it connects on: bit i for side i, in Direction's 3D order down, up, north, south, west, east
    /// (IManagedGridNode.setExposedOnSides).
    pub sides: u8,
    /// AE per tick it draws while on its grid (IManagedGridNode.setIdlePowerUsage).
    pub idle_power: f64,
    /// Takes a channel and works only with one (GridFlags.REQUIRE_CHANNEL).
    pub requires_channel: bool,
    /// The player who placed it (IManagedGridNode.setOwningPlayer); kept for security terminals later.
    pub owner: Option<u128>,
}

impl DeviceNode {
    /// A device on `sides` that needs a channel and draws `idle_power` AE a tick, with no owner.
    pub fn new(sides: u8, idle_power: f64) -> Self {
        Self { sides, idle_power, requires_channel: true, owner: None }
    }

    /// The same node without the need for a channel (an addon block that only stores or relays power).
    pub fn without_channel(self) -> Self {
        Self { requires_channel: false, ..self }
    }

    /// The same node with its owner.
    pub fn owned_by(self, owner: u128) -> Self {
        Self { owner: Some(owner), ..self }
    }
}

/// The device node at `pos` in the host's level is there this tick (call it from the block's server tick).
pub fn report_device_node(host: &mut dyn ServerHost, pos: Pos, node: DeviceNode) {
    crate::net::report_device(host.dimension(), pos, node);
}

/// The device node at `pos` is gone (its block broken or unloaded): it leaves the grid at once.
pub fn remove_device_node(host: &mut dyn ServerHost, pos: Pos) {
    crate::net::remove_external(host.dimension(), pos);
}

/// What the device at `pos` is to its grid now (IManagedGridNode.isActive / isOnline); None when it isn't on one.
pub fn device_status(host: &dyn Host, pos: Pos) -> Option<GridStatus> {
    super::storage::grid_status(host, pos)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn device_node_builders() {
        let base = DeviceNode::new(0b111111, 2.5);
        assert_eq!(base.sides, 0b111111);
        assert_eq!(base.idle_power, 2.5);
        assert!(base.requires_channel);
        assert_eq!(base.owner, None);

        let passive = base.without_channel().owned_by(42);
        assert!(!passive.requires_channel);
        assert_eq!(passive.owner, Some(42));
    }

    #[test]
    fn device_status_matches_net_device_state_when_off_grid() {
        let pos = [999_999, 64, 999_999];
        let (grid, _, _) = crate::net::device_state("minecraft:overworld", pos);
        assert_eq!(grid, None);
    }
}
