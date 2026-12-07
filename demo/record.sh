#!/usr/bin/env bash
#
# Records the demo GIF and MP4 from the working copy in the e2e sandbox.
# The files are release assets, never committed.
#
#   demo/record.sh [out-dir]          # default: .demo/
#   THURBOX_BIN=/dir/with/release/binaries demo/record.sh
set -euo pipefail

OUT="$(mkdir -p "${1:-$(dirname "$0")/../.demo}" && cd "${1:-$(dirname "$0")/../.demo}" && pwd)"
command -v vhs >/dev/null || { echo "vhs not found" >&2; exit 1; }

# shellcheck source=tests/lib/sandbox.sh
. "$(dirname "$0")/../tests/lib/sandbox.sh"

thurbox-cli mod check --json >/dev/null || die "mod check failed"
printf '{"theme": "doom"}\n' >"$(dirname "$UI_DIR")/interface.json"
cat >"$ROOT/tmux.conf" <<'CONF'
set -g status off
set -g default-terminal tmux-256color
set -as terminal-features ',*:RGB'
CONF

point_at() {
  local x y
  read -r _ y _ x <<<"$(card_cells "$1")"
  pointer "$((x + 1))" "$((y + 1))"
}

drive() {
  wait_for 'docs-sweep' "thurbox did not start in the demo" 150
  sleep 2
  send M-v
  sleep 3
  send j
  sleep 1
  send j
  sleep 2
  point_at auth-refactor
  sleep 3
  point_at docs-sweep
  sleep 3
  pointer 2 2
  sleep 1
  wait_for 'NEEDS YOU · 1' "auth-refactor never blocked in the demo" 300
  sleep 3
  send n
  sleep 2
  send t
  sleep 3
  send C-l
  sleep 2
  send C-h
  sleep 3
  send M-v
}

cat >"$ROOT/start.sh" <<START
exec tmux -L '$SOCKET' -f '$ROOT/tmux.conf' new-session -s cards "env PATH='$PATH' '$THURBOX'"
START

cat >"$ROOT/demo.tape" <<TAPE
Output "$OUT/demo.gif"
Output "$OUT/demo.mp4"
Set Shell "bash"
Set FontSize 16
Set Width 1300
Set Height 760
Set Padding 12
Set Framerate 12
Set Theme "Catppuccin Mocha"

Hide
Type "exec bash '$ROOT/start.sh'"
Enter
Sleep 4s
Show
Sleep 35s
TAPE
drive &
DRIVER=$!
vhs "$ROOT/demo.tape"
wait "$DRIVER" || die "the demo driver failed"
echo "demo: $OUT/demo.gif $OUT/demo.mp4"
