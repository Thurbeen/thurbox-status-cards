# Agent rules

status-cards is a thurbox interface pane (Lua) that draws the session column
as cards grouped by what each session needs. Read README.md first.

- For an issue, first write an end-to-end test that reproduces it, and see it
  fail for the intended reason. New behaviour starts with a failing test.
- Never give estimates of time, effort or completion.
- Keep it simple. Prefer a diagram to a long explanation.
- Check versions in registries and release pages; never guess one.
- Write no comments in code.

## Boundaries

- The pane declares no capability. It acts on a session only by handing the
  action to the session tree (`sessions.*`), so the tree's confirmations apply.
- Theme roles only, and `pure = true`.
- One global chord, `alt+v`; every other key is scoped to the cards. Every
  key's action is also a palette command.
- Fields keep fixed columns, and the glyph, name and headers use the session
  tree's columns. `tests/e2e/cards.sh` checks both.
- Media (GIF, video, screenshots) is never committed. `demo/record.sh`
  records in the Doom theme into `.demo/`, and a release carries it.

## Tests

| Command | Proves |
| --- | --- |
| `selene . && stylua --check .` | The Lua is sound and stays in the sandbox |
| `shellcheck -x tests/e2e/cards.sh tests/lib/sandbox.sh tests/independence.sh tests/media.sh tests/recipe.sh demo/record.sh` | The scripts are sound |
| `tests/e2e/cards.sh` | The pane in a real thurbox with real Fleet sessions |
| `tests/independence.sh` | No other mod is required or linked, and README.md has its Interface |
| `tests/recipe.sh` | mod.toml's `[agent]` and RECIPE.md follow thurbox's recipe contract |
| `tests/media.sh` | No media is committed, and the demo records in the Doom theme |

The e2e runs under a throwaway HOME. Inside a thurbox session,
`THURBOX_CONFIG_DIR` points at the real config; the script unsets it and
refuses any interface outside its sandbox. Keep that guard.

`thurbox.yml` is the sandbox contract from the thurbox release CI pins. Keep
it equal to that tag's copy.

## Publishing

Publishing uses the `publish` skill and `.publish.yaml`. Squash merge only,
with a conventional PR title.
