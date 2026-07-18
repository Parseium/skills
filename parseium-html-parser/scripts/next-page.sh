#!/usr/bin/env bash
# Find likely next-page anchors without dumping page content.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: next-page.sh [--session NAME]

Probes common next-link selectors and visible labels (next, ›, →), then prints
compact JSON candidates: [{selector,href}]. Open the page first and keep the
same working directory for playwright-cli session state.
EOF
}

SESSION=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session)
      [[ $# -ge 2 ]] || { echo "next-page.sh: --session requires a name" >&2; exit 1; }
      SESSION="$2"; shift 2 ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    --*) echo "next-page.sh: unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) echo "next-page.sh: unexpected argument: $1" >&2; usage >&2; exit 1 ;;
  esac
done

PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")

"${PW[@]}" run-code "$(cat "$SCRIPT_DIR/next-page.pwcode")" --raw
