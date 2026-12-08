//! The Quantum Computer's shape and capacity (AdvCraftingCPUCalculator, AdvCraftingCPUCluster).

use crate::addons::advanced_ae::quantum::wire::kind_of;
use crate::api::Pos;
use crate::api::hosts::{ClusterRule, CpuCapacity};

pub(crate) struct QuantumRule;
pub(crate) static RULE: QuantumRule = QuantumRule;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Refusal {
    NotCuboid,
    TooBig,
    NoCore,
    TwoCores,
    CoreOnShell,
    StructureInside,
    InnerOnShell,
    TooManyEntanglers,
    TooManyThreaders,
    NotQuantum,
}

pub(crate) fn verify(_blocks: &[(Pos, &str)]) -> Result<(), Refusal> {
    todo!("aae4-rule")
}

pub(crate) fn capacity(_blocks: &[(Pos, &str)]) -> CpuCapacity {
    todo!("aae4-rule")
}

impl ClusterRule for QuantumRule {
    fn owns(&self, block: &str) -> bool {
        kind_of(block).is_some()
    }

    fn valid(&self, blocks: &[(Pos, &str)]) -> bool {
        verify(blocks).is_ok()
    }

    fn capacity(&self, blocks: &[(Pos, &str)]) -> Option<CpuCapacity> {
        Some(capacity(blocks))
    }
}
