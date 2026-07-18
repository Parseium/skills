#!/usr/bin/env bash
# B-vs-D discriminator: count a CSS selector's matches in the rendered DOM vs in
# a plain (no-JS) fetch of the same URL.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: compare-raw-vs-dom.sh [--session NAME] <url> <css-selector>

Opens <url>, counts <css-selector> matches in the JS-rendered DOM, then fetches
the same URL without running JS and counts again. Prints compact JSON:
  {dom_count, raw_count, raw_status, raw_bytes, verdict}

raw_count ≈ dom_count → the data is server-rendered: B tier (`html` parser).
raw_count = 0, dom_count > 0 → browser-only: check for embedded JSON or a
backend API first; browser mode is the last resort.

The no-JS fetch here still sends browser headers — the production 1-credit
fetch is test_parser url-mode; treat that as ground truth. Requires jq. Run
from the same working directory as your other playwright-cli calls (session
state lives in ./.playwright-cli/).
EOF
}

SESSION=""
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session) SESSION="$2"; shift 2 ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[[ ${#ARGS[@]} -ne 2 ]] && { usage >&2; exit 1; }
URL="${ARGS[0]}"
SELECTOR="${ARGS[1]}"

PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")

"${PW[@]}" open "$URL" >/dev/null

B64=$(jq -cn --arg url "$URL" --arg selector "$SELECTOR" \
  '{url: $url, selector: $selector}' | base64 -w0)
"${PW[@]}" eval "() => { window.__pwCompareInput = JSON.parse(atob(\"$B64\")); return true; }" --raw >/dev/null

# Inline (not --filename): playwright-cli restricts file access to the cwd tree,
# and this script may be installed anywhere.
"${PW[@]}" run-code "$(cat "$SCRIPT_DIR/compare-raw-vs-dom.pwcode")" --raw
