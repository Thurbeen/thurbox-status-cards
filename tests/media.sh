#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

status=0
fail() {
  echo "FAIL: $*" >&2
  status=1
}

while IFS= read -r file; do
  fail "media is committed: $file"
done < <(git ls-files | grep -iE '\.(png|jpe?g|gif|webp|bmp|tiff?|mp4|webm|mov|mkv|avi|cast)$|(^|/)(media|captures)/' || true)

script=demo/record.sh
if [ -f "$script" ]; then
  grep -qF '{"theme": "doom"}' "$script" || fail "$script does not set the thurbox theme to doom"
  if grep -nE 'THEME|"theme": *"?\$' "$script"; then
    fail "$script reads the theme from a variable"
  fi
fi

[ "$status" = 0 ] && echo "media: none committed, the demo records in Doom"
exit "$status"
