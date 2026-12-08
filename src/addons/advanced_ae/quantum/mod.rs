//! AdvancedAE's Quantum Computer multiblock (docs/addons/advanced_ae/slices/aae4.md).

#![allow(dead_code)] // Until aae4-integrate calls `register` from register_slice4.

use mod_api::{Registrar, RegistrationContext};

pub(crate) mod blocks;
pub(crate) mod rule;
pub(crate) mod wire;

pub(crate) fn register(r: &mut dyn Registrar, cx: &RegistrationContext) {
    blocks::register(r, cx);
}
