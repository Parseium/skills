#!/usr/bin/env bash
# S-tier detector: open a URL and list the JSON (XHR/fetch) responses the page makes.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: list-json-requests.sh [--session NAME] <url>

Opens <url> in playwright-cli, reloads it while capturing responses, and prints
the JSON responses as compact JSON: [{url, method, status, bytes}], sorted by
size desc, max 20 rows. Large rows are backend-API candidates (S tier): replay
them with plain curl (no browser headers) — if that works, author an `api`
parser on the endpoint URL instead of scraping the page.

Run from the same working directory as your other playwright-cli calls
(session state lives in ./.playwright-cli/).
EOF
}

SESSION=""
URL=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session) SESSION="$2"; shift 2 ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) URL="$1"; shift ;;
  esac
done
[[ -z "$URL" ]] && { usage >&2; exit 1; }

PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")

"${PW[@]}" open "$URL" >/dev/null
# Inline (not --filename): playwright-cli restricts file access to the cwd tree,
# and this script may be installed anywhere.
"${PW[@]}" run-code "$(cat "$SCRIPT_DIR/list-json-requests.pwcode")" --raw
