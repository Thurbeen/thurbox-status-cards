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
cards = {}
for name, y in found.items():
    title = inner[y].rstrip()
    after = title[title.index(name) + len(name):]
    cards[name] = {
        "name": width(title[: title.index(name)]),
        "age_end": width(title) if AGE.search(title) else None,
    }
headers = {}
for line in inner:
    for header in ("NEEDS YOU", "WORKING", "READY FOR REVIEW", "IDLE"):
        if header in line:
            headers[header] = width(line[: line.index(header)])
name_col = next(iter(cards.values()))["name"] if cards else 0
orphans = [
    line for line in inner
    if line.strip(" ▌▏") and not any(h in line for h in headers)
    and not line[: name_col].strip(" ▌▏")
]
print(json.dumps({"cards": cards, "headers": headers, "orphans": orphans}))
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
same("the age", [c["age_end"] for c in cards.values()])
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

log "one session is one row: the expanded view is gone"
columns auth-refactor rate-limit a-much-longer docs-sweep >"$ROOT/columns.json"
python3 - "$ROOT/columns.json" <<'PY' || die "a session takes more than one row: $(cat "$ROOT/columns.json")"
import json, sys
assert json.load(open(sys.argv[1]))["orphans"] == []
PY

log "the card under the pointer is highlighted, apart from the selected one"
row_sgr() { tmux -L "$SOCKET" capture-pane -p -e -t cards | grep "$1" | head -1; }
HOVER_NAME=""
for name in docs-sweep rate-limit a-much-longer; do
  read -r _ _ mark _ <<<"$(card_cells "$name")"
  [ "$mark" = "▌" ] || { HOVER_NAME="$name"; break; }
done
[ -n "$HOVER_NAME" ] || die "every candidate card is selected"
read -r _ HOVER_Y _ HOVER_X <<<"$(card_cells "$HOVER_NAME")"
UNHOVERED="$(row_sgr "$HOVER_NAME")"
pointer "$((HOVER_X + 1))" "$((HOVER_Y + 1))"
for _ in $(seq 25); do
  read -r _ _ mark _ <<<"$(card_cells "$HOVER_NAME")"
  [ "$mark" = "▏" ] && break
  sleep 0.2
done
[ "$mark" = "▏" ] || die "the card under the pointer ($HOVER_NAME) is not marked: '$mark'"
[ "$(row_sgr "$HOVER_NAME")" != "$UNHOVERED" ] || die "the hovered card keeps its unhovered colours"
SELECTED_SGR="$(tmux -L "$SOCKET" capture-pane -p -e -t cards | grep '▌' | head -1)"
python3 - "$(row_sgr "$HOVER_NAME")" "$SELECTED_SGR" <<'PY' || die "the hovered card has the selected card's background"
import re, sys
def backgrounds(line):
    return {m for m in re.findall(r"\x1b\[([0-9;]*)m", line) if "48;" in m}
hovered, selected = backgrounds(sys.argv[1]), backgrounds(sys.argv[2])
assert hovered, "the hovered card has no background"
assert hovered != selected, (hovered, selected)
PY
pointer 2 2
for _ in $(seq 25); do
  read -r _ _ mark _ <<<"$(card_cells "$HOVER_NAME")"
  [ "$mark" != "▏" ] && break
  sleep 0.2
done
[ "$mark" != "▏" ] || die "the highlight stays after the pointer leaves the cards"
[ "$(focused)" = status-cards ] || die "moving the pointer changed the focus to $(focused)"

log "a click selects a card and a double click opens it"
pointer_click() {
  tmux -L "$SOCKET" send-keys -t cards -l "$(printf '\033[<0;%d;%dM\033[<0;%d;%dm' "$1" "$2" "$1" "$2")"
}
pointer_click "$((HOVER_X + 1))" "$((HOVER_Y + 1))"
for _ in $(seq 25); do
  read -r _ _ mark _ <<<"$(card_cells "$HOVER_NAME")"
  [ "$mark" = "▌" ] && break
  sleep 0.2
done
[ "$mark" = "▌" ] || die "a click on $HOVER_NAME did not select it"
sleep 1
pointer_click "$((HOVER_X + 1))" "$((HOVER_Y + 1))"
pointer_click "$((HOVER_X + 1))" "$((HOVER_Y + 1))"
wait_focus agent "a double click on $HOVER_NAME did not open it"
send M-v
wait_focus status-cards "alt+v did not bring focus back to the cards"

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

log "the tree, once chosen, stays through session create, state changes and delete"
column_shows() {
  thurbox-cli ui state --json | python3 -c '
import json, sys
slots = json.load(sys.stdin).get("slots") or []
print(next((s["visible_panes"][0] for s in slots if s.get("slot") == "sessions" and s.get("visible_panes")), ""))'
}
assert_tree_stays() {
  local seconds="$1" what="$2" shown
  for _ in $(seq "$((seconds * 2))"); do
    shown="$(column_shows)"
    [ "$shown" = sessions ] || die "the column went back to '$shown' $what"
    sleep 0.5
  done
}
send t
for _ in $(seq 25); do [ "$(column_shows)" = sessions ] && break; sleep 0.2; done
[ "$(column_shows)" = sessions ] || die "t did not show the tree (column shows '$(column_shows)')"
focus_agent
assert_tree_stays 2 "once focus left the tree"
session late-joiner late-joiner "$(repo late)" "$STUBS/later"
wait_for 'late-joiner' "the new session never showed in the tree" 150
assert_tree_stays 30 "when a session was created and changed state"
fleet delete task docs-sweep >/dev/null
assert_tree_stays 5 "when a session was deleted"
send C-h
for _ in $(seq 25); do [ "$(focused)" = sessions ] && break; sleep 0.2; done
[ "$(focused)" = sessions ] || die "ctrl+h from the agent pane did not reach the tree (focused: '$(focused)')"
assert_tree_stays 2 "when ctrl+h moved focus into the column"
send C-l
wait_focus agent "ctrl+l from the tree did not reach the agent pane"
send C-l
send C-l
sleep 1
send C-h
sleep 1
assert_tree_stays 2 "after a full focus cycle"
send M-v
wait_focus status-cards "alt+v did not bring the cards back"
[ "$(column_shows)" = status-cards ] || die "alt+v did not show the cards"
focus_agent
send C-h
wait_focus status-cards "ctrl+h did not return to the cards the user chose"

log "every action is listed for the palette"
thurbox-cli ui actions --json >"$ROOT/actions.json"
python3 - "$ROOT/actions.json" <<'PY' || die "the cards' actions are not all listed: $(head -c 2000 "$ROOT/actions.json")"
import json, sys
actions = json.load(open(sys.argv[1]))
rows = actions if isinstance(actions, list) else actions.get("actions", [])
ours = {a["name"]: a for a in rows if a.get("owner") == "status-cards"}
for name, chord in {
    "status-cards.switch": "alt+v", "status-cards.leave": "esc", "status-cards.tree": "t",
    "status-cards.next_attention": "n",
}.items():
    assert name in ours, f"{name} is not listed"
    assert chord in (ours[name].get("chords") or []), f"{name} is not bound to {chord}"
    assert ours[name].get("description"), f"{name} has no description"
assert "status-cards.density" not in ours, "the density action is still declared"
for name, words in {
    "status-cards.keep_alive": "or let it pause again",
    "status-cards.restart": "on its conversation",
}.items():
    assert words in ours[name].get("description", ""), f"{name} says '{ours[name].get('description')}'"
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
