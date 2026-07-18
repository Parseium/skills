#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: extract-blob.sh <html-file-or-url> <selector-or-regex> [OUT_FILE]
       extract-blob.sh <html-file-or-url> <selector-or-regex> --out FILE

Write a script element's text, or regex capture group 1, to OUT_FILE (default:
./blob.json). Print only {bytes,top_keys}; never print the page or blob.

Supported selectors:
  #id | script#id | script[id="..."] | script[type="..."]
  script[type="..."]:nth-of-type(N)   Nth matching type, 1-based
  script:nth-of-type(N)                Nth script in document, 1-based
Anything else is treated as a regex. Prefix with regex: to force regex mode.
Leading (?s) is supported; the regex must contain capture group 1.

URL inputs are raw curl fetches with a browser-like User-Agent.
Dependencies: curl (URL inputs), node.
EOF
}

if [[ $# -eq 1 && ( "$1" == "-h" || "$1" == "--help" ) ]]; then
  usage
  exit 0
fi
if [[ $# -lt 2 || $# -gt 4 ]]; then
  usage >&2
  exit 2
fi

source_input=$1
locator=$2
shift 2
out_file='blob.json'
if [[ $# -eq 1 ]]; then
  if [[ "$1" == --out=* ]]; then
    out_file=${1#*=}
  elif [[ "$1" == --out ]]; then
    usage >&2
    exit 2
  else
    out_file=$1
  fi
elif [[ $# -eq 2 && "$1" == "--out" ]]; then
  out_file=$2
elif [[ $# -ne 0 ]]; then
  usage >&2
  exit 2
fi
if [[ -z "$out_file" ]]; then
  printf 'extract-blob.sh: output file must not be empty\n' >&2
  exit 2
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
node_args=("$script_dir/extract-blob.mjs" "$locator" "$out_file")
if [[ "$source_input" =~ ^https?:// ]]; then
  user_agent='Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'
  curl --fail --location --silent --show-error --compressed --max-time 30 \
    --user-agent "$user_agent" "$source_input" | node "${node_args[@]}"
else
  if [[ ! -f "$source_input" ]]; then
    printf 'extract-blob.sh: file not found: %s\n' "$source_input" >&2
    exit 1
  fi
  node "${node_args[@]}" < "$source_input"
fi
