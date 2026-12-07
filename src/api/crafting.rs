//! Crafting requests (lane s0-seam-storage; docs/addon-api.md, seam 2).
//!
//! A mod asks the grid of a node to craft, and follows the job by its link: what ME Requester needs. The job is
//! worked out and started as a machine's (AE2's Crafting Card on an export bus or interface: CRAFT_LESS, a CPU chosen
//! for automation); its final output goes into the network, where the requester takes it from. Requests are
//! answered at once (the plan is worked out on the server thread, bounded as a machine's).
//!
//! A link is a job id. AE2 forgets a finished job's end at a restart: `status` then answers `Unknown`, which a
//! requester treats as "no job runs for this link" (ICraftingLink read back with no CPU is cancelled, as in Java).
//!
//! Mirrors: `appeng.api.networking.crafting.ICraftingService` (isCraftable, getCraftables, isRequesting,
//! isRequestingAny, beginCraftingCalculation with CalculationStrategy.CRAFT_LESS, submitJob),
//! `appeng.api.networking.crafting.ICraftingRequester` (getRequestedJobs, jobStateChange),
//! `appeng.api.networking.crafting.ICraftingLink` (isCanceled, isDone, cancel, getCraftingID).

use super::{AeKey, ApiError, Pos};
use mod_api::{Host, ServerHost};

/// A crafting job a mod asked for (ICraftingLink): its job id. Save it with `id` and make it again with `from_id`.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct CraftingLink(u128);

impl CraftingLink {
    /// ICraftingLink.getCraftingID.
    pub fn id(self) -> u128 {
        self.0
    }

    /// A link saved with `id`.
    pub fn from_id(id: u128) -> Self {
        Self(id)
    }
}

/// Who asked (ICraftingRequester's host): the requester's block, so `links_of` and `take_ended` answer per block.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Requester {
    pub dimension: &'static str,
    pub pos: Pos,
}

/// Where a job stands (ICraftingLink.isDone / isCanceled, and the CPU's progress while it runs).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub enum JobState {
    /// On a CPU: how much of the final output is still to come, of how much.
    Running { remaining: i64, total: i64 },
    /// Finished: the final output went into the network.
    Done,
    /// Cancelled (by a player, `cancel`, or its CPU broken); what the CPU held went back into the network.
    Cancelled,
    /// No job with this id is known now (it ended before a restart, or never ran).
    Unknown,
}

/// ICraftingService.isCraftable on the grid of `pos`: a pattern or an emitter set to "emit to craft" makes `key`.
pub fn is_craftable(host: &dyn Host, pos: Pos, key: &AeKey) -> bool {
    let _ = (host, pos, key);
    todo!("s0-seam-storage: autocraft::craftables")
}

/// ICraftingService.getCraftables: every key the grid of `pos` can make.
pub fn craftables(host: &dyn Host, pos: Pos) -> Vec<AeKey> {
    let _ = (host, pos);
    todo!("s0-seam-storage: autocraft::craftables")
}

/// ICraftingService.isRequesting (`Some(key)`: a CPU of the grid waits for it) / isRequestingAny (`None`: any CPU of
/// the grid has a job).
pub fn is_requesting(host: &dyn Host, pos: Pos, key: Option<&AeKey>) -> bool {
    let _ = (host, pos, key);
    todo!("s0-seam-storage: autocraft::grid_waiting")
}

/// Asks the grid of `pos` to craft up to `amount` of `key` (CRAFT_LESS: as much as it can make now) for `requester`:
/// the job's link and how much it will make. Refused with why (`NotOnGrid`, `Offline`, `NotCraftable`,
/// `AlreadyCrafting`, `NoCpu`, `MissingIngredients`).
pub fn request(host: &mut dyn ServerHost, pos: Pos, key: &AeKey, amount: i64, requester: Requester) -> Result<(CraftingLink, i64), ApiError> {
    let _ = (host, pos, key, amount, requester);
    todo!("s0-seam-storage: autocraft::request_for_machine")
}

/// Where the job of `link` stands.
pub fn status(link: CraftingLink) -> JobState {
    let _ = link;
    todo!("s0-seam-storage: autocraft::job_progress + the ended table")
}

/// ICraftingLink.cancel: cancels the job (its CPU's items go back into the network). False when it isn't running.
pub fn cancel(host: &mut dyn ServerHost, link: CraftingLink) -> bool {
    let _ = (host, link);
    todo!("s0-seam-storage: autocraft::cancel_job")
}

/// ICraftingRequester.getRequestedJobs: the links `requester` asked for that haven't ended (this session).
pub fn links_of(requester: Requester) -> Vec<CraftingLink> {
    let _ = requester;
    todo!("s0-seam-storage")
}

/// ICraftingRequester.jobStateChange, polled: the links of `requester` that ended since the last call, with how
/// (`Done` or `Cancelled`). Each end is answered once.
pub fn take_ended(requester: Requester) -> Vec<(CraftingLink, JobState)> {
    let _ = requester;
    todo!("s0-seam-storage")
}

/// Hook (s0-seam-hooks calls it from `autocraft::run_cpus`, beside `craft_cards::job_ended`): a job ended, done or
/// cancelled. With no request made through this module it does nothing.
#[allow(dead_code)] // Called once s0-seam-hooks lands.
pub(crate) fn job_ended(craft_id: u128, done: bool) {
    let _ = (craft_id, done);
}
