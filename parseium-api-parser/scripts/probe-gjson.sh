#!/usr/bin/env bash
# Probe a useful local approximation of gjson paths without server calls.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: probe-gjson.sh <json-file> <path>...

Evaluate dot paths, integer array indexes, # counts, #.field fan-out, and \.
escaped dots locally. Prints one compact JSON object per path:
  {path,kind,sample}
Samples contain at most two values, each capped near 120 characters.
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac
[[ $# -ge 2 ]] || { usage >&2; exit 1; }
[[ -f "$1" ]] || { echo "JSON file not found: $1" >&2; exit 1; }

node "$SCRIPT_DIR/probe-gjson.mjs" "$@"
