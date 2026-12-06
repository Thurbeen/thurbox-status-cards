#!/usr/bin/env bash
# shellcheck disable=SC2034
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PANE_FILE="thurbox-status-cards/plugins/05_status-cards.lua"

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() {
  printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2
  if [ -n "${SOCKET:-}" ]; then
    printf '%s\n' '--- last frame ---' >&2
    capture >&2 || true
  fi
  if [ -n "${FLEET_DIR:-}" ] && [ -f "$FLEET_DIR/up.log" ]; then
    printf '%s\n' '--- fleet up ---' >&2
    tail -n 40 "$FLEET_DIR/up.log" >&2 || true
    printf '%s\n' '--- fleet tasks ---' >&2
    fleet list task 2>&1 | head -c 6000 >&2 || true
    for task in auth-refactor rate-limit; do fleet status task "$task" 2>&1 | head -40 >&2 || true; done
  fi
  exit 1
}

bin() {
  local name="$1"
  if [ -n "${THURBOX_BIN:-}" ]; then echo "$THURBOX_BIN/$name"; else command -v "$name"; fi
}
THURBOX="$(bin thurbox)" || die "thurbox not found"
THURBOX_CLI="$(bin thurbox-cli)" || die "thurbox-cli not found"
FLEET="$(bin fleet)" || die "fleet not found"
RUNTIME_MUX="$(bin runtime-mux)" || die "runtime-mux not found"
WORKSPACE_GIT="$(bin workspace-git)" || die "workspace-git not found"
for tool in tmux python3 git; do
  command -v "$tool" >/dev/null || die "$tool not found"
done

ROOT="$(mktemp -d "${TMPDIR:-/tmp}/thurbox-status-cards-e2e.XXXXXX")"
export HOME="$ROOT/home" XDG_CONFIG_HOME="$ROOT/config" XDG_DATA_HOME="$ROOT/data"
export XDG_STATE_HOME="$ROOT/state" XDG_CACHE_HOME="$ROOT/cache"
export TMUX_TMPDIR="$ROOT/tmux" THURBOX_SOCKET="status-cards-e2e-agents"
unset THURBOX_CONFIG_DIR THURBOX_DATA_DIR THURBOX_UI_DIR TMUX
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" "$TMUX_TMPDIR"
BIN="$ROOT/bin"
mkdir -p "$BIN"
for tool in "$THURBOX" "$THURBOX_CLI" "$FLEET" "$RUNTIME_MUX" "$WORKSPACE_GIT"; do ln -s "$tool" "$BIN/"; done
export PATH="$BIN:$PATH"
SOCKET="status-cards-e2e"
FLEET_PID=""
cleanup() {
  tmux -L "$SOCKET" kill-server >/dev/null 2>&1 || true
  tmux -L "$THURBOX_SOCKET" kill-server >/dev/null 2>&1 || true
  if [ -n "$FLEET_PID" ]; then
    kill "$FLEET_PID" >/dev/null 2>&1 || true
    wait "$FLEET_PID" 2>/dev/null || true
  fi
  if [ -n "${KEEP:-}" ]; then echo "sandbox kept at $ROOT"; else rm -rf "$ROOT"; fi
}
trap cleanup EXIT INT TERM

capture() { tmux -L "$SOCKET" capture-pane -p -t cards; }
send() { tmux -L "$SOCKET" send-keys -t cards "$@"; }
pointer() { tmux -L "$SOCKET" send-keys -t cards -l "$(printf '\033[<35;%d;%dM' "$1" "$2")"; }
card_cells() {
  capture | python3 -c '
import sys
frame = sys.stdin.read().split("\n")
top = next(i for i, l in enumerate(frame) if "Sessions" in l)
left = frame[top].index(frame[top].lstrip()[0])
for y, line in enumerate(frame[top + 1:], top + 1):
    body = line[left + 1:]
    if sys.argv[1] in body:
        print(left + 1, y, body[0].strip() or "blank", left + 1 + body.index(sys.argv[1]))
        break
' "$1"
}
focused() {
  thurbox-cli ui state --json | python3 -c 'import json, sys; print(json.load(sys.stdin).get("focused_pane") or "")'
}
wait_for() {
  local pattern="$1" what="$2" tries="${3:-75}"
  for _ in $(seq "$tries"); do
    if capture | grep -Eq -- "$pattern"; then return 0; fi
    sleep 0.2
  done
  die "$what"
}
wait_focus() {
  for _ in $(seq 50); do
    [ "$(focused)" = "$1" ] && return 0
    sleep 0.2
  done
  die "$2 (focused: '$(focused)')"
}
focus_agent() {
  thurbox-cli ui action session.focus --session "$(thurbox-cli ui state --json |
    python3 -c 'import json, sys; print(json.load(sys.stdin).get("selected_session") or "")')" >/dev/null
  wait_focus agent "the agent pane never took focus"
}

log "a Fleet on runtime-mux with four stub agents"
FLEET_DIR="$ROOT/fleet"
mkdir -p "$FLEET_DIR/workspaces"
export FLEET_CONFIG="$FLEET_DIR/config.toml" RUNTIME_MUX_CONFIG="$FLEET_DIR/runtime-mux.toml"
cat >"$FLEET_CONFIG" <<'TOML'
version = 1

[data]
dir = "store"

[runtimes.mux]
program = "runtime-mux"
callTimeoutMs = 10000
keyPrefix = "status-cards-e2e"
TOML
printf "[workspace]\nroot = '%s'\n" "$FLEET_DIR/workspaces" >"$RUNTIME_MUX_CONFIG"
fleet init >/dev/null
fleet up >"$FLEET_DIR/up.log" 2>&1 </dev/null &
FLEET_PID=$!

STUBS="$ROOT/stubs"
mkdir -p "$STUBS"
stub() {
  local name="$1"
  shift
  {
    echo '#!/bin/sh'
    printf '%s\n' "$@"
    echo 'exec cat >/dev/null'
  } >"$STUBS/$name"
  chmod +x "$STUBS/$name"
}
stub working "printf '\\033]2;Editing src/limiter.rs\\007'" "fleet signal working '{}'"
stub idle "printf '\\033]2;Waiting for your prompt\\007'" "fleet signal idle '{}'"
stub later "printf '\\033]2;Writing migrations\\007'" "fleet signal working '{}'" \
  "sleep 25" "printf '\\033]2;Wants: psql migrate\\007'" "fleet signal blocked '{}'"

repo() {
  local dir="$ROOT/repos/$1"
  mkdir -p "$dir"
  echo "# $1" >"$dir/README.md"
  git -C "$dir" init -q -b main
  git -C "$dir" -c user.email=e2e@thurbox -c user.name=e2e add -A
  git -C "$dir" -c user.email=e2e@thurbox -c user.name=e2e commit -q -m init
  echo "$dir"
}
session() {
  local task="$1" name="$2" dir="$3" harness="$4"
  printf '{"apiVersion":"fleet/v1alpha1","kind":"Task","metadata":{"name":"%s","labels":{"thurbox.dev/name":"%s"}},"spec":{"harness":"%s","host":"local","workspace":["file://%s"],"dispatch":true}}\n' \
    "$task" "$name" "$harness" "$dir" | fleet apply --create-only -f - >/dev/null
}
API="$(repo api-server)"
for line in $(seq 41); do echo "line $line" >>"$API/README.md"; done
session auth-refactor auth-refactor "$(repo auth)" "$STUBS/later"
session rate-limit rate-limit "$API" "$STUBS/working"
session a-much-longer-session-name a-much-longer-session-name "$(repo web-app)" "$STUBS/working"
session docs-sweep docs-sweep "$(repo docs)" "$STUBS/idle"

log "the working copy in a scratch interface"
UI_DIR="$(thurbox-cli mod dir | sed -n 's/^dir: //p')"
case "$UI_DIR" in "$ROOT"/*) ;; *) die "interface '$UI_DIR' is outside the sandbox" ;; esac
thurbox-cli mod new seed >/dev/null
rm -f "$UI_DIR"/mods/*_seed.lua
ln -sfn "$HERE" "$UI_DIR/thurbox-status-cards"
cat >>"$UI_DIR/mods.toml" <<TOML

[[mod]]
src  = "git+file://$HERE"
file = "$PANE_FILE"
TOML
thurbox-cli mod check --json >"$ROOT/check.json" || die "mod check failed: $(cat "$ROOT/check.json")"
python3 - "$ROOT/check.json" <<'PY' || die "mod check does not load the cards: $(cat "$ROOT/check.json")"
import json, sys
check = json.load(open(sys.argv[1]))
assert check["ok"] is True
assert check["loaded"][0] == "status-cards", check["loaded"]
PY

