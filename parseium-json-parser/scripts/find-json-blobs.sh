#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: find-json-blobs.sh <url>

Fetch the raw response with curl and report JSON-bearing <script> tags as compact JSON:
  [{locator,bytes,parses_as_json,top_keys,pattern?}]

"locator" is an id/type/nth selector hint for json_source.selector. Assignment
scripts also include a Go-regexp "pattern" hint whose capture group 1 is the
balanced JSON value. This deliberately inspects the raw fetch, not a rendered DOM.

Dependencies: curl, node.
EOF
}

if [[ $# -eq 1 && ( "$1" == "-h" || "$1" == "--help" ) ]]; then
  usage
  exit 0
fi
if [[ $# -ne 1 ]]; then
  usage >&2
  exit 2
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
user_agent='Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'

curl --fail --location --silent --show-error --compressed --max-time 30 \
  --user-agent "$user_agent" "$1" | node "$script_dir/find-json-blobs.mjs"
