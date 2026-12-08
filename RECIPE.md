# status-cards

The session column as one-line cards grouped by what each session needs from
you, with the session tree one key away.

## What you see

A focusable pane `status-cards` in the `sessions` slot, switched with the
session tree in the same column. Cards fall in four groups: NEEDS YOU, WORKING,
READY FOR REVIEW and IDLE. Each shows the state glyph, the name, what the
agent is doing, `ctx` (context used) when the agent reports it, and how long
the session has been in its state. `alt+v` opens it from anywhere, and the
**Cards** pill does the same.

## Interface

- Reads: `thurbox.sessions` (`id`, `name`, `status`, `status_source`,
  `status_since_ms`, `activity`, `state_why`, `notification`, `keep_alive`,
  `host`, `repo`, `repos`), `thurbox.metrics.sessions[id].agent.context_used_percent`,
  `thurbox.printing`, `thurbox.hover`, `thurbox.focus`, and
  `thurbox.registry.keys` and `.commands`. The `focus.pane` event
  (`payload.to`). The store keys `selected` (a session id to select),
  `focus_session` (a session id to select, set back to `nil`) and
  `sessions.menu_extra` (thurbox's own list of extra session-menu entries,
  `{ [owner] = { { label, action } | "sep", ... } }`; entries whose action is
  declared join the right-click menu). No file and no setting.
- Runs: no program. It declares no capability. It hands every session action
  (`sessions.start`, `.pause`, `.keep_alive`, `.restart`, and the menu's
  `.open`, `.rename`, `.editor`, `.restart_fresh`, `.delete`) to thurbox's
  shipped session tree, `mods/10_sessions.lua`.
- Exposes: no setting and no `user.*` event. It writes `store.selected` (the
  selected card's session id) and `store.menu` (the right-click menu). The
  action `status-cards.select` takes `session_id` (string, required) and
  selects that card. The palette lists `status-cards.switch`, `.next`,
  `.previous`, `.first`, `.last`, `.page_up`, `.page_down`, `.open`,
  `.next_attention`, `.start`, `.pause`, `.keep_alive`, `.restart`, `.tree`
  and `.leave`.
- Keys: `alt+v` opens the cards, or leaves them (global). `j`/`k` or
  `down`/`up`, `g`/`G`, `pageup`/`pagedown` move, `enter` opens the session in
  the agent pane, `n` jumps to the next session that needs you, `s` starts,
  `p` pauses, `a` toggles keep alive, `R` restarts, `t` shows the session tree
  and `esc` goes back, all while focused.

## Setup

1. Run `thurbox-cli mod check`. It warns that `10_sessions.lua` has no pill
   of its own (`t` reaches it), and thurbox 3.38.0 also warns that the pane
   handles `on_click`. Both are expected. No `layout.lua` line is needed.
2. Check that the shipped session tree `mods/10_sessions.lua` is in the
   interface directory. If the user removed it, tell them: without it, `t`,
   `s`, `p`, `a` and `R` only say "the session tree is not loaded".

## Integration

This mod provides no topic and accepts none.

## Watch out

- It needs thurbox 3.38.0 or later.
- It replaces what the session column shows: the cards come up instead of the
  tree, and a restart opens the cards again even after `t`. Tell the user
  `alt+v` and `t` switch between them.
- Pause, restart and delete go through the session tree, so its confirmations
  still apply.
- Another mod may claim `alt+v`. `mod check` names a clash.

## Remove

none. After `thurbox-cli mod remove`, the column shows the session tree
again.

## Done when

`thurbox-cli mod check` exits 0, and `alt+v` shows the sessions as cards
under group headers such as NEEDS YOU and IDLE.
