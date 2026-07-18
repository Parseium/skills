#!/usr/bin/env bash
# Test whether a JSON endpoint survives a plain standalone GET replay.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: replay-check.sh <api-url>

Replay <api-url> with a bare curl GET (no cookies or browser headers) and print
compact JSON: {status,content_type,bytes,is_json,top_keys}. The response body is
never printed. top_keys contains at most eight keys from an object root.
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac
[[ $# -eq 1 ]] || { usage >&2; exit 1; }
URL="$1"

TMP_WORK=$(mktemp -d "${TMPDIR:-/tmp}/parseium-replay.XXXXXX")
trap 'rm -rf "$TMP_WORK"' EXIT
BODY_FILE="$TMP_WORK/body"

METRICS=$(curl -sS -L --max-time 30 \
  -A "Parseium API parser reconnaissance/1.0" \
  -o "$BODY_FILE" \
  -w '%{http_code}\n%{content_type}\n%{size_download}' \
  "$URL")
mapfile -t VALUES <<<"$METRICS"
STATUS="${VALUES[0]:-0}"
CONTENT_TYPE="${VALUES[1]:-}"
BYTES="${VALUES[2]:-0}"

node -e '
const fs = require("fs");
const [file, status, contentType, bytes] = process.argv.slice(1);
const raw = fs.readFileSync(file, "utf8");
let parsed;
let isJSON = true;
try { parsed = JSON.parse(raw); } catch (_) { isJSON = false; }
const topKeys = isJSON && parsed !== null && typeof parsed === "object" && !Array.isArray(parsed)
  ? Object.keys(parsed).slice(0, 8) : [];
process.stdout.write(JSON.stringify({
  status: Number(status),
  content_type: contentType || null,
  bytes: Number(bytes),
  is_json: isJSON,
  top_keys: topKeys,
}) + "\n");
' "$BODY_FILE" "$STATUS" "$CONTENT_TYPE" "$BYTES"
