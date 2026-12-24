//! AE2's terminal for a grid node that is another mod's block (`api::menu::open_terminal_at`): a menu with no block,
//! checked as a terminal's (the node on the grid, the player in reach).

use crate::cells::{key_of, with_count};
use crate::storage::{self, Scope};
use crate::util::{Fields, PlaceCopy, Pos, debug, here};
use mod_api::*;
use std::collections::HashMap;
use std::sync::Mutex;

pub(crate) const MENU: &str = "ae2:node_terminal";
const QUICK_MOVE: i32 = 1;

#[derive(Clone, Copy, Debug, PartialEq)]
struct Session {
    dim: &'static str,
    node: Pos,
    /// The menu's window, once known.
    window: Option<i32>,
}

static SERVER: Mutex<Option<HashMap<u128, Session>>> = Mutex::new(None);

fn with<R>(f: impl FnOnce(&mut HashMap<u128, Session>) -> R) -> R {
    let mut g = SERVER.lock().unwrap_or_else(|e| e.into_inner());
    f(g.get_or_insert_with(HashMap::new))
}

fn session(player: u128) -> Option<Session> {
    with(|m| m.get(&player).copied())
}

/// The node of the player's node terminal.
pub(crate) fn node_of(player: u128) -> Option<Pos> {
    session(player).map(|s| s.node)
}

/// AEBaseMenu.stillValid: within 8 blocks of the node.
fn in_reach(at: [f64; 3], node: Pos) -> bool {
    (0..3).map(|i| (at[i] - f64::from(node[i]) - 0.5).powi(2)).sum::<f64>() <= 64.0
}

fn stands(host: &dyn Host, player: u128, dim: &str, node: Pos) -> bool {
    if dim != host.dimension() || !crate::net::has_node(host.dimension(), node) {
        return false;
    }
    let Some(body) = host.player(player).and_then(|p| p.body(host)) else { return false };
    let entity = body.entity();
    entity.level(host) == here(host) && entity.position(host).is_some_and(|at| in_reach(at, node))
}

/// Whether the player's node terminal may still act: its node reported in this level and in reach.
pub(crate) fn session_ok(host: &dyn Host, player: u128) -> bool {
    session(player).is_some_and(|s| stands(host, player, s.dim, s.node))
}

pub(crate) fn open(host: &mut dyn ServerHost, player: u128, node: Pos, crafting: bool) -> bool {
    // A crafting grid is kept on the terminal's block or item; another mod's block holds none for AE2.
    if crafting || !stands(&*host, player, host.dimension(), node) {
        return false;
    }
    if session(player).is_some() {
        close(host, player);
    }
    install(host, player, node, MenuReplace::CloseFirst)
}

/// A sub-menu's return to the node terminal (ISubMenuHost.returnToMainMenu), with every check of a first open.
pub(crate) fn reopen(host: &mut dyn ServerHost, player: u128, node: Pos) -> bool {
    end(player);
    stands(&*host, player, host.dimension(), node) && install(host, player, node, MenuReplace::InPlace)
}

fn install(host: &mut dyn ServerHost, player: u128, node: Pos, replace: MenuReplace) -> bool {
    crate::cells::ids(&*host);
    let Some(key) = host.menu_keys().into_iter().find(|k| k.id(&*host).is_some_and(|n| n.as_str() == MENU)) else {
        debug(&format!("node terminal: no menu type {MENU}"));
        return false;
    };
    let dim = host.dimension();
    let mut request = ModMenuOpen::new(key, Text::translate("gui.ae2.Terminal", Vec::new()));
    request.replace = replace;
    request.pos = Some(node);
    // The session first: `menu_still_valid` asks for it as the menu installs.
    with(|m| m.insert(player, Session { dim, node, window: None }));
    let opened = match host.player(player) {
        Some(p) => p.open_mod_menu(host, request),
        None => Ok(None),
    };
    let Ok(Some(menu)) = opened else {
        with(|m| m.remove(&player));
        return false;
    };
    let window = menu.container_id(&*host).filter(|w| *w > 0);
    with(|m| {
        if let Some(s) = m.get_mut(&player) {
            s.window = window;
        }
    });
    storage::opened_remote(player, dim, node, "ae2:terminal");
    true
}

/// The session and its viewer record end.
pub(crate) fn end(player: u128) {
    if with(|m| m.remove(&player)).is_some() && storage::is_remote(player) {
        storage::closed(player);
    }
}

fn close(host: &mut dyn ServerHost, player: u128) {
    if crate::submenu::is_open(player) {
        crate::submenu::close(host, player);
        return;
    }
    if let Some(menu) = host.player(player).and_then(|p| p.container_menu(&*host))
        && menu.kind(&*host).flatten().as_deref() == Some(MENU)
        && menu.close_container(host)
        && session(player).is_none()
    {
        return;
    }
    end(player);
}

/// Not while a sub-menu is open over it: the node stays its host.
fn removed(player: u128, window: i32) {
    let Some(s) = session(player) else { return };
    if s.window.is_some_and(|w| w != window) || crate::submenu::keeps_host(player) {
        return;
    }
    end(player);
}

pub(crate) fn player_tick(host: &mut dyn ServerHost, player: u128) {
    let Some(s) = session(player) else { return };
    // A sub-menu checks its host itself.
    if !crate::submenu::is_open(player) && !stands(&*host, player, s.dim, s.node) {
        close(host, player);
    }
}

pub(crate) fn logged_out(player: u128) {
    with(|m| m.remove(&player));
}

pub(crate) fn forget_all() {
    *SERVER.lock().unwrap_or_else(|e| e.into_inner()) = None;
}

/// AEBaseMenu.quickMoveStack from the player's inventory: into the network, what it doesn't take stays.
fn quick_move_in(host: &mut dyn ServerHost, player: u128, node: Pos, slot: i32) {
    if !crate::net::device_state(host.dimension(), node).2 {
        return;
    }
    let Some(p) = host.player(player) else { return };
    let Some(stack) = (ItemPlace::PlayerSlot { player, slot }).stack_owned(host) else { return };
    if p.set_inventory_slot(host, slot as u32, None).is_err() {
        return;
    }
    let key = key_of(&*host, &stack);
    let stored = storage::insert(host, Scope::Grid(node), None, &key, i64::from(stack.count())).clamp(0, i64::from(stack.count())) as u32;
    if let Some(left) = with_count(&stack, stack.count() - stored)
        && p.set_inventory_slot(host, slot as u32, Some(left.clone())).is_err()
    {
        crate::wrench::give_or_drop(host, player, left);
    }
}

fn clicked(host: &mut dyn ServerHost, event: &MenuClickedEvent<'_>) -> Flow {
    let player = event.uuid;
    if event.mode != QUICK_MOVE || event.slot < 0 {
        return Flow::Continue;
    }
    let Some(node) = node_of(player).filter(|_| session_ok(&*host, player)) else { return Flow::Cancel };
    let Some(menu) = host.player(player).and_then(|p| p.container_menu(&*host)) else { return Flow::Cancel };
    if let Some(MenuSlotBacking::Player(index)) = menu.slot_backing(&*host, event.slot as usize)
        && index < 36
    {
        quick_move_in(host, player, node, index as i32);
    }
    Flow::Cancel
}

pub(crate) struct NodeMenu;

#[mod_api::sunrise_part]
impl MenuPart for NodeMenu {
    fn menu_button_valid(&self, _host: &dyn Host, _event: &mut MenuButtonValidEvent<'_>) -> Flow {
        Flow::Cancel
    }

    /// `storage::menu_button` checks the node and the reach again (`viewer_for_button`), the rate and the power.
    fn menu_button(&self, event: &mut MenuButtonEvent<'_>) {
        let (player, id) = (event.context.player, event.context.id);
        let Some(node) = node_of(player) else { return };
        storage::menu_button(event.subject.host(), player, node, id, &mut Fields::default(), &mut *event.carried);
    }

    fn menu_clicked(&self, host: &mut dyn ServerHost, event: &mut MenuClickedEvent<'_>) -> Flow {
        clicked(host, event)
    }

    fn menu_removed(&self, _host: &mut dyn ServerHost, event: &mut MenuRemovedEvent<'_>) {
        removed(event.uuid, event.window);
    }

    /// This hook has no host: the node and the reach are `player_tick`'s.
    fn menu_still_valid(&self, _cx: &dyn LoopContext, event: &mut MenuStillValidEvent<'_>) {
        event.valid = session(event.player).is_some();
    }
}

pub(crate) fn register(r: &mut dyn Registrar) {
    r.menu_part(MENU, NodeMenu);
    if let Err(e) = r.register_menu_screen(MENU, std::sync::Arc::new(menu_screen)) {
        debug(&format!("screens: {MENU}: {e}"));
    }
}

fn menu_screen(_host: &dyn ClientHost, _open: MenuScreenOpen<'_>) -> Option<MenuScreen> {
    Some(
        MenuScreen::new(crate::screens::screen(MENU)?)
            .with_draw(move |host, frame, d| crate::screens::screen_draw(host, MENU, d, frame.origin))
            .with_click(move |host, frame, right| crate::screens::screen_click(host, MENU, frame.at, right))
            .with_tooltip(move |host, frame, _slot, lines| {
                if !lines.is_empty() {
                    return;
                }
                let mut own: Vec<String> = Vec::new();
                crate::screens::screen_tooltip(host, MENU, frame.at, &mut own);
                lines.extend(own.into_iter().map(|l| (Text::literal(l), u32::MAX)));
            }),
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::mp_tests::support::{OVERWORLD, StubHost};

    #[test]
    fn reach_is_eight_blocks_from_the_nodes_middle() {
        let node = [10, 64, 10];
        assert!(in_reach([10.5, 64.5, 18.5], node));
        assert!(!in_reach([10.5, 64.5, 18.6], node));
    }

    #[test]
    fn no_terminal_without_a_node_in_this_level_in_reach_or_for_crafting() {
        let mut host = StubHost::new(OVERWORLD);
        let player = 0x7e41;
        host.stand(player, [0.5, 70.0, 0.5]);
        assert!(!open(&mut host, player, [0, 70, 0], false), "nothing reported there");
        assert!(!open(&mut host, player, [0, 70, 0], true), "no crafting grid on another mod's block");
        assert_eq!(node_of(player), None);
        assert!(!session_ok(&host, player));
    }
}
