#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

script=demo/record.sh
status=0

git rev-parse --git-dir >/dev/null 2>&1 || {
  echo "FAIL: not a git checkout, nothing to scan" >&2
  exit 1
}

fail() {
  echo "FAIL: $*" >&2
  status=1
}

while IFS= read -r file; do
  fail "media is committed: $file"
done < <(git ls-files | grep -iE '\.(png|jpe?g|gif|webp|bmp|tiff?|mp4|webm|mov|mkv|avi|cast)$|(^|/)(media|captures)/' || true)

if [ ! -f "$script" ]; then
  fail "$script is missing, so nothing proves the demo records in Doom"
else
  grep -qxF "printf '{\"theme\": \"doom\"}\\n' >\"\$(dirname \"\$UI_DIR\")/interface.json\"" "$script" ||
    fail "$script does not write the thurbox theme doom to interface.json"
  if grep -nE 'THEME|theme[^a-z]*\$' "$script"; then
    fail "$script reads the theme from a variable"
  fi
fi

[ "$status" = 0 ] && echo "media: none committed, the demo records in Doom"
exit "$status"
