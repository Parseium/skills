#!/usr/bin/env bash
# Time data-ready selector candidates without dumping the page.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: wait-candidates.sh [--session NAME] <url> <selector> [<selector>...]

Loads <url>, polls candidate CSS selectors for up to 15 seconds, and prints:
  {candidates:[{selector,found,ms,error?}],elapsed_ms}

Use the earliest stable data-container selector for waitForBrowser. Do not wait
on a spinner or loading indicator. Run from one working directory because
playwright-cli session state lives in ./.playwright-cli/.
EOF
}

SESSION=""
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session)
      [[ $# -ge 2 ]] || { echo "wait-candidates.sh: --session requires a name" >&2; exit 1; }
      SESSION="$2"; shift 2 ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    --*) echo "wait-candidates.sh: unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[[ ${#ARGS[@]} -ge 2 ]] || { usage >&2; exit 1; }

URL="${ARGS[0]}"
SELECTORS_JSON=$(printf '%s\n' "${ARGS[@]:1}" | jq -Rsc 'split("\n")[:-1]')
PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")
INPUT_B64=$(jq -cn --arg url "$URL" --argjson selectors "$SELECTORS_JSON" \
  '{url:$url,selectors:$selectors}' | base64 | tr -d '\n')

"${PW[@]}" open about:blank >/dev/null
"${PW[@]}" eval "() => { window.__pwWaitInput = JSON.parse(atob(\"$INPUT_B64\")); return true; }" --raw >/dev/null
"${PW[@]}" run-code "$(cat "$SCRIPT_DIR/wait-candidates.pwcode")" --raw
