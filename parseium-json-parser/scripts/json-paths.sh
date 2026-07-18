#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: json-paths.sh <json-file> [<needle>]

Without a needle, print the top-level shape (at most 30 keys). With a needle,
walk leaf values and print at most 20 matching gjson paths. String matching is
case-insensitive containment; numeric matching is equality. Array matches include
the concrete index and a repeating-array "#" path hint. Output stays under 2 KB.

Dependency: node.
EOF
}

if [[ $# -eq 1 && ( "$1" == "-h" || "$1" == "--help" ) ]]; then
  usage
  exit 0
fi
if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage >&2
  exit 2
fi
if [[ ! -f "$1" ]]; then
  printf 'json-paths.sh: file not found: %s\n' "$1" >&2
  exit 1
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
node "$script_dir/json-paths.mjs" "$@"
