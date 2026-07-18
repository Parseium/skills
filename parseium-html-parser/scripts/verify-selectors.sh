#!/usr/bin/env bash
# Verify all CSS field selectors in one compact browser evaluation.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: verify-selectors.sh [--session NAME] [--item <item-selector>] '<fields-json>'

fields-json: [{"name":"title","selector":"h3 a","attr":"title"}, ...]
With --item, selectors resolve inside every matched item. Without it, each
selector resolves once against the document. Prints compact JSON:
  {item_count,per_field:{name:{matched,nulls,sample}}}

Open the page first. Run from one working directory because playwright-cli
session state lives in ./.playwright-cli/.
EOF
}

SESSION=""
ITEM=""
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session)
      [[ $# -ge 2 ]] || { echo "verify-selectors.sh: --session requires a name" >&2; exit 1; }
      SESSION="$2"; shift 2 ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    --item)
      [[ $# -ge 2 ]] || { echo "verify-selectors.sh: --item requires a selector" >&2; exit 1; }
      ITEM="$2"; shift 2 ;;
    --item=*) ITEM="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    --*) echo "verify-selectors.sh: unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[[ ${#ARGS[@]} -eq 1 ]] || { usage >&2; exit 1; }

PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")
FIELDS_B64=$(printf '%s' "${ARGS[0]}" | base64 | tr -d '\n')
ITEM_B64=$(printf '%s' "$ITEM" | base64 | tr -d '\n')

"${PW[@]}" eval "() => {
  window.__pwSelectorInput = JSON.parse(atob(\"$FIELDS_B64\"));
  window.__pwSelectorItem = atob(\"$ITEM_B64\") || null;
  return true;
}" --raw >/dev/null
"${PW[@]}" run-code "$(cat "$SCRIPT_DIR/verify-selectors.pwcode")" --raw
