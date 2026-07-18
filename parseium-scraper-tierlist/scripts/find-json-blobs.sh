#!/usr/bin/env bash
# A-tier detector: find large JSON blobs in <script> tags and check whether each
# one survives a plain (non-browser) fetch of the same URL.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: find-json-blobs.sh [--session NAME] [<url>]

Scans document.scripts in the rendered page for entries > 1 KB that are (or
contain) JSON, prints compact JSON:
  [{selector_hint, id, type, kind, bytes, top_keys, in_raw_fetch}]

kind: "json" (tag text is a JSON document — usable as a `json` parser
json_source selector) or "window_assign" (window.X = {...} — use a
json_source pattern). in_raw_fetch tells you whether the blob's marker is
present in a plain curl fetch of the page: true → A tier (`json` parser);
false → the blob only exists after JS runs (D tier, see
parseium-browser-scraping).

With <url> the page is opened first; without it the current page is scanned.
Requires jq. Run from the same working directory as your other playwright-cli
calls (session state lives in ./.playwright-cli/).
EOF
}

SESSION=""
URL=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session) SESSION="$2"; shift 2 ;;
    --session=*) SESSION="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) URL="$1"; shift ;;
  esac
done

PW=(playwright-cli)
[[ -n "$SESSION" ]] && PW=(playwright-cli "-s=$SESSION")

if [[ -n "$URL" ]]; then
  "${PW[@]}" open "$URL" >/dev/null
else
  URL=$("${PW[@]}" eval "() => location.href" --raw | jq -r .)
fi

EVAL_JS='() => {
  const out = [];
  let ldIdx = -1;
  [...document.scripts].forEach((s, i) => {
    const text = s.textContent || "";
    const isLd = (s.type || "") === "application/ld+json";
    if (isLd) ldIdx++;
    if (text.length < 1024) return;
    let parsed = null, kind = "json", marker = s.id ? ("id=\"" + s.id + "\"") : null, assignName = null;
    try { parsed = JSON.parse(text); } catch (e) {
      const m = text.match(/(?:window\.|var\s+|let\s+|const\s+)([A-Za-z_$][A-Za-z0-9_$]*)\s*=\s*[{\[]/);
      if (!m) return;
      kind = "window_assign";
      assignName = m[1];
      marker = marker || m[0];
      // Extract the balanced {...}/[...] literal — the tag may hold more code after it.
      const open = text.slice(m.index).search(/[{\[]/) + m.index;
      let depth = 0, inStr = false, esc = false, end = -1;
      for (let j = open; j < text.length; j++) {
        const c = text[j];
        if (esc) { esc = false; continue; }
        if (c === "\\") { esc = true; continue; }
        if (c === "\"") { inStr = !inStr; continue; }
        if (inStr) continue;
        if (c === "{" || c === "[") depth++;
        else if (c === "}" || c === "]") { depth--; if (depth === 0) { end = j + 1; break; } }
      }
      if (end > 0) { try { parsed = JSON.parse(text.slice(open, end)); } catch (e2) { parsed = null; } }
    }
    if (parsed === null && kind === "json") return;
    let keys = null;
    const root = Array.isArray(parsed) ? parsed[0] : parsed;
    if (root && typeof root === "object") keys = Object.keys(root).slice(0, 8);
    if (Array.isArray(parsed)) keys = ["(array:" + parsed.length + ")"].concat(keys || []).slice(0, 8);
    const hint = s.id ? "script#" + s.id
      : isLd ? "script[type=\"application/ld+json\"] (nth: " + ldIdx + ")"
      : "document.scripts[" + i + "]";
    if (!marker && isLd) marker = "application/ld+json";
    if (!marker && keys && keys.length && !keys[0].startsWith("(array:")) marker = "\"" + keys[0] + "\"";
    out.push({ selector_hint: hint, id: s.id || null, type: s.type || null, var: assignName,
               kind, bytes: text.length, top_keys: keys, marker });
  });
  return out.slice(0, 12);
}'

BLOBS=$("${PW[@]}" eval "$EVAL_JS" --raw)

RAW_HTML=$(curl -sL --max-time 20 -A "Mozilla/5.0" "$URL" || true)

echo "$BLOBS" | jq -c --arg raw "$RAW_HTML" '
  [ .[] | . as $b
    | .in_raw_fetch = (if $b.marker == null then null
                       else (($raw | contains($b.marker))) end)
    | del(.marker) ]'
