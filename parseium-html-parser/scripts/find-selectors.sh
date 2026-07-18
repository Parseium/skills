#!/usr/bin/env bash
# Reverse lookup visible values and return compact, ranked CSS candidates.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: find-selectors.sh [--session NAME] [--contains] '["value 1","value 2"]'

Finds rendered elements by visible text (exact match by default; substring with
--contains) and prints, per value, at most five ranked CSS candidates:
  [{value,candidates:[{selector,matched_count}]}]

Stable ids, attributes, and class chains rank ahead of structural nth-of-type
paths. Open the page first and keep the same working directory for session state.
EOF
}

SESSION=""
CONTAINS=false
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session)
      [[ $# -ge 2 ]] || { echo "find-selectors.sh: --session requires a name" >&2; exit 1; }
      SESSION="$2"; shift 2 ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    --contains) CONTAINS=true; shift ;;
    -h|--help) usage; exit 0 ;;
    --*) echo "find-selectors.sh: unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[[ ${#ARGS[@]} -eq 1 ]] || { usage >&2; exit 1; }

PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")
VALUES_B64=$(printf '%s' "${ARGS[0]}" | base64 | tr -d '\n')

"${PW[@]}" eval "() => {
  window.__pwFindInput = JSON.parse(atob(\"$VALUES_B64\"));
  window.__pwFindContains = $CONTAINS;
  return true;
}" --raw >/dev/null
"${PW[@]}" run-code "$(cat "$SCRIPT_DIR/find-selectors.pwcode")" --raw
