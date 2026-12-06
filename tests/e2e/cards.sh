#!/usr/bin/env bash
#
# Acceptance: the status cards take the session column, group sessions by what
# they need, keep every field in one column (the same columns as the session
# tree), follow the shared keymap, and install and remove from git.
#
# A real `fleet` with `runtime-mux` and a real `thurbox` in a private tmux
# server, all under a throwaway HOME. Stub agents report their state with
# `fleet signal`. The pane is the working copy, linked into a scratch interface.
#
#   tests/e2e/cards.sh
#   THURBOX_BIN=/dir/with/release/binaries tests/e2e/cards.sh
#   KEEP=1 tests/e2e/cards.sh     # keep the sandbox and print where
set -euo pipefail

# shellcheck source=tests/lib/sandbox.sh
. "$(dirname "$0")/../lib/sandbox.sh"

COLUMNS_SCRIPT="$ROOT/columns.py"
cat >"$COLUMNS_SCRIPT" <<'PY'
import json, re, sys, unicodedata

def width(text):
    return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in text)

frame = sys.stdin.read().split("\n")
top = next(i for i, line in enumerate(frame) if "Sessions" in line)
left = frame[top].index(frame[top].lstrip()[0])
inner = []
for line in frame[top + 1:]:
    body = line[left:]
    edges = [i for i, ch in enumerate(body) if ch in "│┃"]
    if not edges or edges[0] != 0 or len(edges) < 2:
        break
    inner.append(body[1 : edges[1]])

names = sys.argv[1:]
found = {}
for y, line in enumerate(inner):
    for name in names:
        if name not in found and name in line:
            found[name] = y
AGE = re.compile(r"\d+[smhdwy]$")
RIGHT = re.compile(r"(\d|%|━)$")
cards = {}
for name, y in found.items():
    title = inner[y].rstrip()
    below = [inner[y + d] for d in (1, 2) if y + d < len(inner)]
    cards[name] = {
        "name": width(title[: title.index(name)]),
        "age_end": width(title) if AGE.search(title) else None,
        "detail": [width(line) - width(line.lstrip(" ▌")) for line in below if line.strip(" ▌")],
        "right_end": [width(line.rstrip()) for line in below if RIGHT.search(line.rstrip())],
    }
headers = {}
for line in inner:
    for header in ("NEEDS YOU", "WORKING", "READY FOR REVIEW", "IDLE"):
        if header in line:
            headers[header] = width(line[: line.index(header)])
print(json.dumps({"width": max(map(width, inner)) if inner else 0, "cards": cards, "headers": headers}))
PY
columns() { capture | python3 "$COLUMNS_SCRIPT" "$@"; }

assert_aligned() {
  local label="$1"
  columns auth-refactor rate-limit a-much-longer docs-sweep >"$ROOT/columns.json"
  python3 - "$ROOT/columns.json" "$label" <<'PY' || die "$label: the cards are not aligned: $(cat "$ROOT/columns.json")"
import json, sys
layout = json.load(open(sys.argv[1]))
cards = layout["cards"]
assert len(cards) == 4, f"{sys.argv[2]}: expected 4 cards, found {sorted(cards)}"
def same(what, values):
    values = [v for v in values if v is not None]
    assert len(set(values)) <= 1, f"{sys.argv[2]}: {what} sits in columns {values}"
same("the name", [c["name"] for c in cards.values()])
same("the lines under a name", [d for c in cards.values() for d in c["detail"]] + [cards["rate-limit"]["name"]])
same("the right-hand fields", [e for c in cards.values() for e in c["right_end"] + [c["age_end"]]])
same("the group headers", list(layout["headers"].values()))
PY
}

log "launching thurbox"
tmux -L "$SOCKET" new-session -d -s cards -x 120 -y 40 "env PATH='$PATH' '$THURBOX'"
wait_for 'Sessions' "thurbox drew no session column" 150
wait_for 'WORKING · ' "the cards drew no WORKING group" 150
wait_for 'docs-sweep' "the cards drew no docs-sweep card" 150
wait_for 'a-much-longer' "the cards drew no long-named card" 150

log "every field sits in one column, at two terminal widths"
sleep 2
assert_aligned "120 columns"
CARDS_NAME="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["cards"]["docs-sweep"]["name"])' "$ROOT/columns.json")"
CARDS_HEADER="$(python3 -c 'import json,sys; h=json.load(open(sys.argv[1]))["headers"]; print(next(iter(h.values())))' "$ROOT/columns.json")"
tmux -L "$SOCKET" resize-window -t cards -x 180 -y 40
sleep 2
assert_aligned "180 columns"
tmux -L "$SOCKET" resize-window -t cards -x 120 -y 40
sleep 1

log "alt+v enters the cards from the agent pane; esc and alt+v go back"
focus_agent
send M-v
wait_focus status-cards "alt+v from the agent pane did not focus the cards"
send Escape
wait_focus agent "esc in the cards did not return to the agent pane"
send M-v
wait_focus status-cards "alt+v did not focus the cards a second time"
send M-v
wait_focus agent "alt+v in the cards did not return to the agent pane"

log "t shows the tree in the same columns; alt+v from the tree enters the cards"
send M-v
wait_focus status-cards "alt+v did not focus the cards"
send t
wait_focus sessions "t did not show the tree"
wait_for '▾' "the tree is not drawn"
TREE_NAME="$(capture | python3 -c '
import sys, unicodedata
def width(t): return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in t)
frame = sys.stdin.read().split("\n")
top = next(i for i, l in enumerate(frame) if "Sessions" in l)
left = frame[top].index(frame[top].lstrip()[0])
for line in frame[top + 1:]:
    body = line[left + 1:]
    if "docs-sweep" in body and "▾" not in body:
        print(width(body[: body.index("docs-sweep")]))
        break
')"
[ "$TREE_NAME" = "$CARDS_NAME" ] || die "switching moves the name: column $CARDS_NAME in the cards, $TREE_NAME in the tree"
TREE_HEADING="$(capture | python3 -c '
import sys, unicodedata
def width(t): return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in t)
frame = sys.stdin.read().split("\n")
top = next(i for i, l in enumerate(frame) if "Sessions" in l)
left = frame[top].index(frame[top].lstrip()[0])
for line in frame[top + 1:]:
    body = line[left + 1:]
    if "▾ docs" in body:
        print(width(body[: body.index("docs")]))
        break
')"
[ "$TREE_HEADING" = "$CARDS_HEADER" ] || die "group headers start at column $CARDS_HEADER, the tree's repo headings at $TREE_HEADING"
send M-v
wait_focus status-cards "alt+v from the tree did not focus the cards"

log "v folds the cards to compact rows and back"
send v
wait_for 'compact' "v did not show compact rows"
send v
wait_for ' cards ' "v did not bring the cards back"

log "the bottom border names the keys that work"
wait_for 'needs you' "the bottom border shows no key hints"

log "a session that blocks moves to NEEDS YOU"
wait_for 'NEEDS YOU · 1' "auth-refactor never reached NEEDS YOU" 300
for _ in $(seq 25); do
  capture | awk '/NEEDS YOU/{getline; print}' | grep -q 'auth-refactor' && break
  sleep 0.2
done
capture | awk '/NEEDS YOU/{getline; print}' | grep -q 'auth-refactor' ||
  die "the card under NEEDS YOU is not auth-refactor once it has slid there"
assert_aligned "after the move"

log "every action is listed for the palette"
thurbox-cli ui actions --json >"$ROOT/actions.json"
python3 - "$ROOT/actions.json" <<'PY' || die "the cards' actions are not all listed: $(head -c 2000 "$ROOT/actions.json")"
import json, sys
actions = json.load(open(sys.argv[1]))
rows = actions if isinstance(actions, list) else actions.get("actions", [])
ours = {a["name"]: a for a in rows if a.get("owner") == "status-cards"}
for name, chord in {
    "status-cards.switch": "alt+v", "status-cards.leave": "esc", "status-cards.tree": "t",
    "status-cards.density": "v", "status-cards.next_attention": "n",
}.items():
    assert name in ours, f"{name} is not listed"
    assert chord in (ours[name].get("chords") or []), f"{name} is not bound to {chord}"
    assert ours[name].get("description"), f"{name} has no description"
PY

log "install and remove from git"
SCRATCH="$ROOT/scratch-config"
(
  export XDG_CONFIG_HOME="$SCRATCH"
  git -C "$HERE" rev-parse HEAD >/dev/null 2>&1 || die "the working copy is not a git checkout"
  dir="$(thurbox-cli mod dir | sed -n 's/^dir: //p')"
  case "$dir" in "$ROOT"/*) ;; *) die "scratch interface '$dir' is outside the sandbox" ;; esac
  thurbox-cli mod install "git+file://$HERE" >/dev/null || die "mod install from git failed"
  thurbox-cli mod check --json | python3 -c 'import json,sys; c=json.load(sys.stdin); assert c["ok"] and c["loaded"][0]=="status-cards", c' ||
    die "the git install does not load the cards"
  thurbox-cli mod remove status-cards >/dev/null || die "mod remove status-cards failed"
  [ ! -e "$dir/thurbox-status-cards" ] || die "mod remove left the clone behind"
  ! grep -q status-cards "$dir/mods.toml" || die "mod remove left the entry in mods.toml"
)

log "PASS"
