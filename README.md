# thurbox-status-cards

A [thurbox](https://github.com/Thurbeen/thurbox) mod that shows the session
column as cards, grouped by what each session needs from you. The session tree
stays one key away.

![Sessions as cards grouped by what needs you](https://github.com/Thurbeen/thurbox-status-cards/releases/download/v0.1.1/demo.gif)

[Demo video (MP4)](https://github.com/Thurbeen/thurbox-status-cards/releases/download/v0.1.1/demo.mp4)

## Install

```sh
thurbox-cli mod install git+https://github.com/Thurbeen/thurbox-status-cards
thurbox-cli mod check
```

`thurbox-cli mod update` fetches a newer version.

You do not edit `layout.lua`.
`mod check` passes with two warnings. The pane handles `on_click`, and
`10_sessions.lua` has no pill of its own; `t` reaches it.

## What it shows

| Group | Session states |
| --- | --- |
| NEEDS YOU | blocked, failed, unreachable |
| WORKING | working, background, running |
| READY FOR REVIEW | done |
| IDLE | every other state |

Each card is one row:

- the state glyph and the name, in the same columns as the session tree;
- what the agent is doing, or for a blocked session what it waits for, when
  the column has room;
- `ctx 72%`, the share of its context window the agent has used, when an agent
  reports it. It turns to the warning colour at 70%;
- how long the session has been in its state. When Fleet does not say, the
  age counts from the change the cards saw.

A card slides to its new group when its state changes, and pulses for two
seconds. The bottom border shows the keys that fit.

## Keys and palette actions

`alt+v` is global. Every other key works while the cards have focus. You can
rebind them in `ui.json` `bindings`.

| Key | What it does |
| --- | --- |
| `alt+v` | focus the cards; in the cards, go back to the previous pane |
| `j` / `k`, `down` / `up` | next or previous card |
| `g` / `G` | first or last card |
| `pageup` / `pagedown` | a page of cards up or down |
| `enter` | open the session in the agent pane |
| `n` | next session that needs you (NEEDS YOU or READY FOR REVIEW) |
| `s` | start a stopped session |
| `p` | pause a running session |
| `a` | keep a session from pausing when idle, or let it pause again |
| `R` | restart a session on its conversation |
| `t` | show the session tree |
| `esc` | go back to the previous pane |

After `t`, the column shows the tree until `alt+v` brings the cards back.
thurbox does not store this choice, so a restart opens the cards.

Palette actions (`Ctrl+P`): `status-cards.switch`, `status-cards.next`,
`status-cards.previous`, `status-cards.first`, `status-cards.last`,
`status-cards.page_up`, `status-cards.page_down`, `status-cards.open`,
`status-cards.next_attention`, `status-cards.start`, `status-cards.pause`,
`status-cards.keep_alive`, `status-cards.restart`, `status-cards.tree` and
`status-cards.leave`. Scripts can call `status-cards.select` with a
`session_id` argument to select a card.

Mouse:

- The **Cards** pill does what `alt+v` does.
- The card under the pointer is highlighted.
- A click selects a card; a double click opens it.
- A right click on a card opens the session menu: Open, Rename, Open in
  editor, Start, Pause, Keep alive, Restart, Restart fresh and Delete, plus
  the entries other mods add through `store["sessions.menu_extra"]`.
- A right click on empty space offers New session and Show the tree.

The session tree's global keys act on the selected card.

## Settings

None.

## Remove

```sh
thurbox-cli mod remove git+https://github.com/Thurbeen/thurbox-status-cards
```

The column shows the tree again.

## Requirements

- thurbox 3.38.0 or later.
- The shipped session tree, `mods/10_sessions.lua`. The cards pass every
  session action to it, so its confirmations for pause, restart and delete
  still apply. Without it, `t`, `s`, `p`, `a` and `R` say "the session tree is
  not loaded".
- No capabilities. The pane reads the session list and metrics thurbox
  publishes, and listens for the `focus.pane` event.
- Linux and macOS. Only Linux is tested.

## Develop

| Command | Proves |
| --- | --- |
| `selene . && stylua --check .` | The Lua is sound and stays inside the mod sandbox |
| `shellcheck -x tests/e2e/cards.sh tests/lib/sandbox.sh demo/record.sh` | The scripts are sound |
| `tests/e2e/cards.sh` | The pane works in a real thurbox with real Fleet sessions, and installs and removes from git |
| `demo/record.sh` | Records `demo.gif` and `demo.mp4` into `.demo/` for a release |

The e2e needs tmux, git, python3, and `thurbox`, `thurbox-cli`, `fleet`,
`runtime-mux` and `workspace-git` from the thurbox release CI pins
(`THURBOX_BIN=<dir>` names their directory). It runs under a throwaway HOME.
`demo/record.sh` also needs `vhs`.

## License

MIT
