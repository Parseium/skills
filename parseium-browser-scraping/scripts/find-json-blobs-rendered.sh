#!/usr/bin/env bash
# Find structured JSON sources in the rendered DOM without printing blobs.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: find-json-blobs-rendered.sh [--session NAME] <url>

Loads <url> in a browser, scans rendered document.scripts for JSON sources
larger than 1 KB, and prints compact JSON:
  [{selector_hint,id,type,var,kind,bytes,top_keys}]

kind is "json" for strict tag text or "window_assign" for an assignment with
a strict JSON literal. Probe this before authoring rendered-DOM selectors.
Run from one working directory because session state is cwd-scoped.
EOF
}

SESSION=""
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session)
      [[ $# -ge 2 ]] || { echo "find-json-blobs-rendered.sh: --session requires a name" >&2; exit 1; }
      SESSION="$2"; shift 2 ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    --*) echo "find-json-blobs-rendered.sh: unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[[ ${#ARGS[@]} -eq 1 ]] || { usage >&2; exit 1; }

PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")
URL_B64=$(printf '%s' "${ARGS[0]}" | base64 | tr -d '\n')

"${PW[@]}" open about:blank >/dev/null
"${PW[@]}" eval "() => { window.__pwBlobURL = atob(\"$URL_B64\"); return true; }" --raw >/dev/null
"${PW[@]}" run-code "$(cat "$SCRIPT_DIR/find-json-blobs-rendered.pwcode")" --raw
