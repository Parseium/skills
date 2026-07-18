#!/usr/bin/env bash
# Print one repeating item's outerHTML, never the whole page.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: dump-item.sh [--session NAME] <css-selector>

Prints the first match's outerHTML as a JSON string. Output is capped at 4 KB
of HTML and ends with [truncated] when capped. Open the page first and run from
the same working directory as other playwright-cli calls (session state lives
in ./.playwright-cli/).
EOF
}

SESSION=""
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session)
      [[ $# -ge 2 ]] || { echo "dump-item.sh: --session requires a name" >&2; exit 1; }
      SESSION="$2"; shift 2 ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    --*) echo "dump-item.sh: unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[[ ${#ARGS[@]} -eq 1 ]] || { usage >&2; exit 1; }

PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")
SELECTOR_B64=$(printf '%s' "${ARGS[0]}" | base64 | tr -d '\n')

"${PW[@]}" eval "() => {
  const node = document.querySelector(atob(\"$SELECTOR_B64\"));
  if (!node) return null;
  const html = node.outerHTML;
  const bytes = new TextEncoder().encode(html);
  if (bytes.length <= 4096) return html;
  return new TextDecoder().decode(bytes.slice(0, 4096)) + \"\\n[truncated]\";
}" --raw
