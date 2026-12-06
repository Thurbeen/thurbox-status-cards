# thurbox-status-cards

The [thurbox](https://github.com/Thurbeen/thurbox) session column as cards,
grouped by what each session needs from you. The session tree stays one key
away.

![Sessions as cards grouped by what needs you](https://github.com/Thurbeen/thurbox-status-cards/releases/download/v0.1.0/demo.gif)

[Demo video (MP4)](https://github.com/Thurbeen/thurbox-status-cards/releases/download/v0.1.0/demo.mp4)

## Install and remove

```bash
thurbox-cli mod install git+https://github.com/Thurbeen/thurbox-status-cards
thurbox-cli mod remove status-cards
```

The install clones this repository into your interface directory as
`thurbox-status-cards/`. You do not edit `layout.lua`. The remove takes the
clone and its `mods.toml` entry away, and the column shows the tree again.

Requirements:

- thurbox 3.38.0 or later.
- The shipped session tree, `mods/10_sessions.lua`. The cards hand every
  session action to it.
- Tested on Linux. The pane is plain Lua with no platform code.

## What it shows

Sessions are grouped by state:

- **NEEDS YOU**: blocked, failed or unreachable.
- **WORKING**: working, in the background, or running.
- **READY FOR REVIEW**: done.
- **IDLE**: everything else.

Each card has three lines:

1. The state glyph, the name, and how long the session has been in that state.
   When Fleet does not say, the age counts from the change the cards saw.
2. The host (when it is not local), the repo and the branch. On the right,
   `ctx 72%` and a thin gauge: how much of its context window the agent has
   used, when the agent reports it. Both turn to the warning colour past 70%.
3. What the agent says it is doing. On the right, the uncommitted lines added
   and removed (`+41 -12`), and `cpu 12%` when thurbox measures the session's
   CPU use and the line has room.

Every field keeps its column from card to card. The glyph and the name sit in
the columns the session tree gives them, host and repo indent included, so
switching between the two does not move them. Group headers start where the
tree's repo headings do. The age, `ctx`, the gauge, the line counts and `cpu`
each have a fixed width, right-aligned to one edge, so a longer name, age or
count never moves them. A field no session has is left out. A field some
sessions lack is left blank on their cards. A narrow column drops `cpu` first,
then the gauge.

A card slides to its new group when its state changes, and its background
pulses for two seconds. Its selection moves with it. `v` folds every card to
one line, which keeps `ctx` and the age. The bottom border shows the keys that
fit.

## Keys

The keys follow the shared keymap of the thurbox look mods. `alt+v` is the only
global chord; every other key works while the cards have focus. All of them are
declared in the pane, so `ui.json` `bindings` can rebind them, and the command
palette (`ctrl+space`, keys view) lists every action.

| Key | What it does | Scope |
|---|---|---|
| `alt+v` | focus the cards; in the cards, back to the pane you came from | global |
| `j` / `k`, `down` / `up` | next or previous card | cards |
| `g` / `G` | first or last card | cards |
| `pageup` / `pagedown` | a page of cards up or down | cards |
| `enter` | open the session in the agent pane | cards |
| `v` | cards or compact rows | cards |
| `n` | next session that needs you (blocked, failed, unreachable or done) | cards |
| `s` | start a stopped session | cards |
| `p` | pause a running session | cards |
| `a` | keep a session from pausing when idle, or let it pause again | cards |
| `R` | restart a session on its conversation | cards |
| `t` | show the session tree | cards |
| `esc` | back to the pane you came from | cards |

The **Cards** pill in the action band does what `alt+v` does. A right click on
a card opens the session menu: open, rename, editor, start, pause, keep alive,
restart, restart fresh and delete, plus the entries other mods add through
`store["sessions.menu_extra"]`. A click selects a card, and a double click
opens it. The tree's global keys still act on the card you selected.

## Capabilities

None. The pane declares no `run`, `files`, `sessions` or `program` capability.
It reads the session list and the metrics thurbox already publishes. It hands
each session action to the session tree, which asks you to confirm a pause, a
restart or a delete as it always does. If the tree is turned off, `t` and the
forwarded keys say "the session tree is not loaded" and do nothing.

## What `mod check` says

The check passes. It prints two warnings, and neither one is an error:

- The pane handles `on_click`. The check notes this for every pane that is not
  bundled. The pane also declares `status-cards.select` with a `session_id`
  argument, so a script can select a card without a click.
- `10_sessions.lua` is in a switch slot without a pill of its own. `t` in the
  cards and **Show the tree** in their menu reach it.

## Development

| Command | Proves |
| --- | --- |
| `selene . && stylua --check .` | The Lua is sound and stays inside the mod sandbox |
| `tests/e2e/cards.sh` | Grouping, column alignment (also against the tree), the keymap, the palette listing, and install and remove from git, in a real thurbox with real Fleet sessions |
| `demo/record.sh` | Records `demo.gif` and `demo.mp4` into `.demo/`, for a release |

The e2e needs tmux, git, python3, and `thurbox`, `thurbox-cli`, `fleet` and
`runtime-mux` from the thurbox release CI pins (`THURBOX_BIN=<dir>` names
their directory). It runs under a throwaway HOME.

## License

MIT
