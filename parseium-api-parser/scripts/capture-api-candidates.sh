#!/usr/bin/env bash
# Capture JSON XHR/fetch responses from a page load or caller-supplied interaction.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: capture-api-candidates.sh [--session NAME] <url> [<interaction-js>]

Open <url> with playwright-cli and print JSON XHR/fetch responses as compact
JSON: [{url,method,status,bytes}], sorted by bytes descending, max 20.

When <interaction-js> is present, capture while evaluating it in the page. It
may be an expression or function, for example:
  "() => document.querySelector('button.next')?.click()"
Without it, reload the page while capturing.

Run from the same working directory as related playwright-cli calls; session
state lives in ./.playwright-cli/. Use --session to isolate parallel recons.
EOF
}

SESSION=""
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session)
      [[ $# -ge 2 ]] || { echo "--session requires a name" >&2; exit 1; }
      SESSION="$2"
      shift 2
      ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done

[[ ${#ARGS[@]} -ge 1 && ${#ARGS[@]} -le 2 ]] || { usage >&2; exit 1; }
URL="${ARGS[0]}"
INTERACTION="${ARGS[1]:-}"

PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")

"${PW[@]}" open "$URL" >/dev/null

INTERACTION_B64=$(printf '%s' "$INTERACTION" | base64 | tr -d '\n')
"${PW[@]}" eval "() => { window.__pwApiCaptureInput = { interaction: new TextDecoder().decode(Uint8Array.from(atob(\"$INTERACTION_B64\"), c => c.charCodeAt(0))) }; return true; }" --raw >/dev/null

# Inline (not --filename): playwright-cli restricts file access to the cwd tree,
# and this skill may be installed elsewhere.
"${PW[@]}" run-code "$(cat "$SCRIPT_DIR/capture-api-candidates.pwcode")" --raw
