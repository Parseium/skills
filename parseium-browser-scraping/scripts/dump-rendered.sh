#!/usr/bin/env bash
# Capture one rendered DOM locally without printing page content.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: dump-rendered.sh [--session NAME] <url> [<wait-selector>]

Opens <url>, optionally waits up to 15 seconds for <wait-selector>, and saves
document.documentElement.outerHTML to a new file in the current directory.
Prints the absolute path on one line, then compact JSON:
  {bytes,title,wait_selector_found}

HTML is never printed. Run from one working directory because playwright-cli
session state lives in ./.playwright-cli/. Requires jq.
EOF
}

SESSION=""
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session)
      [[ $# -ge 2 ]] || { echo "dump-rendered.sh: --session requires a name" >&2; exit 1; }
      SESSION="$2"; shift 2 ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    --*) echo "dump-rendered.sh: unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[[ ${#ARGS[@]} -ge 1 && ${#ARGS[@]} -le 2 ]] || { usage >&2; exit 1; }

URL="${ARGS[0]}"
WAIT_SELECTOR="${ARGS[1]:-}"
PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")

INPUT_B64=$(jq -cn --arg url "$URL" --arg selector "$WAIT_SELECTOR" \
  '{url:$url,selector:$selector}' | base64 | tr -d '\n')
"${PW[@]}" open about:blank >/dev/null
"${PW[@]}" eval "() => { window.__pwDumpInput = JSON.parse(atob(\"$INPUT_B64\")); return true; }" --raw >/dev/null
META=$("${PW[@]}" run-code "$(cat "$SCRIPT_DIR/dump-rendered.pwcode")" --raw)

OUT="$PWD/rendered-$(date +%Y%m%d-%H%M%S)-$$.html"
DOM_JSON=$("${PW[@]}" eval '() => document.documentElement.outerHTML' --raw)
printf '%s' "$DOM_JSON" | jq -jr . >"$OUT"
BYTES=$(wc -c <"$OUT" | tr -d ' ')

printf '%s\n' "$OUT"
jq -c --argjson bytes "$BYTES" '.bytes=$bytes' <<<"$META"
