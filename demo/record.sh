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
Type "exec '$THURBOX'"
Enter
Sleep 4s
Show
Sleep 2s
Alt+v
Sleep 3s
Type "j"
Sleep 1s
Type "j"
Sleep 1s
Sleep 14s
Type "n"
Sleep 2s
Type "v"
Sleep 3s
Type "v"
Sleep 1500ms
Type "t"
Sleep 3s
Alt+v
Sleep 3s
Escape
Sleep 2s
TAPE
vhs "$ROOT/demo.tape"
echo "demo: $OUT/demo.gif $OUT/demo.mp4"
