---
name: parseium-regex-parser
description: Author and verify Parseium v2 `regex` parsers over raw response bodies using Go RE2 capture groups, typed fields, transforms, and free body-mode dry-runs. Use for plain text, JavaScript bundles, simple feeds/sitemaps, CSV-ish bodies, or isolated values that structured extraction cannot reach; covers safe raw-body recon, `multiple` arrays, RE2 failures, and the final production-path check.
---

# Parseium regex parser

Extract from a raw response body with a fetch-only `regex` parser. This is C tier: it
costs the same 1 credit/URL as `html` and `json`, but it is the most brittle of the
three. Use **parseium-scraper-tierlist** first when the source is not yet proven.

## Prefer a structured parser whenever possible

**For one stubborn value in an otherwise structured page, keep the `html` or `json`
parser and add a per-field `regex` transform. Do not replace the whole parser with
regex.** This preserves selectors/paths, list grouping, and stable typed records:

```json
{
  "name": "build_id",
  "selector": "script#app-state",
  "transform": [
    { "op": "regex", "pattern": "buildId[=:]\\s*[\"']([^\"']+)", "group": 1 }
  ]
}
```

See **parseium-html-parser** or **parseium-json-parser** for the surrounding config.
Use a whole `regex` parser only when the raw body itself is the awkward format:

- plain text or `key=value` diagnostics;
- JavaScript bundles with version/config literals but no strict JSON value;
- simple sitemaps, feeds, or CSV-ish endpoints where field-level matching is enough;
- HTML too malformed for dependable selectors, after structured options fail.

## Capture without dumping the body

Prove the value exists in a plain fetch. Save the body; never print a page, bundle, or
feed into agent context.

```sh
URL='https://www.cloudflare.com/cdn-cgi/trace'
curl -sS --fail --location --compressed "$URL" -o /tmp/body.txt
cut -d= -f1 /tmp/body.txt | sed -n '1,80p'   # key names only
```

Use targeted probes such as `rg -n '^(http|tls|warp)=' /tmp/body.txt`. Keep output to
the few candidate lines and record byte count with `wc -c`; do not `cat` a large body.
The 1-credit fetch parser sees this response text without JavaScript execution.

## Author the config

Every regex field is independent. The exact field surface is:

| Key                   | Meaning                                                                                                 |
| --------------------- | ------------------------------------------------------------------------------------------------------- |
| `name`                | Required unique output key matching `[a-zA-Z_][a-zA-Z0-9_]{0,47}`.                                      |
| `pattern`             | Required Go RE2 pattern with at least one capture group.                                                |
| `group`               | Capture to return; omit for group 1, otherwise use `1..n`.                                              |
| `multiple`            | `false` returns the first capture; `true` returns every capture as an array.                            |
| `type`                | `string` (default), `int`, `float`, `bool`, or `date`; dates also use `layout` and optional `timezone`. |
| `transform`           | Ordered `trim`, `no_trim`, `normalize_ws`, `regex`, `replace`, `map`, or `resolve_url` operations.      |
| `required`, `default` | Warn on null, or replace a missing/unconvertible value.                                                 |

Patterns are validated when the config is parsed, then compiled once per field for
extraction. With `multiple`, that compiled expression finds all non-overlapping
matches. A missing single match becomes null (or `default`); no multiple matches
becomes `[]`. Transforms run on each captured string before typing and defaulting.

Whole-field patterns have no `flags` key. Put RE2 flags in the pattern: `(?m)` for
line anchors, `(?s)` for dot matching newlines, or `(?i)` for case-insensitivity. A
`regex` transform instead accepts `pattern`, optional `group`, and optional `flags`
(`i`).

## Respect Go RE2

Go RE2 is linear-time and deliberately excludes lookahead, lookbehind, and
backreferences. Use explicit delimiters and capture the wanted value:

```text
(?m)^version=([^\r\n]+)$
```

Do not invent PCRE syntax. This body-mode call fails during config validation, before
extraction or billing:

```text
test_parser {
  "config": {
    "type": "regex",
    "fields": [{ "name": "lookahead", "pattern": "(?=x)(x)" }]
  },
  "body": "x"
}
```

The HTTP handler returns 422 exactly:

```json
{
  "detail": "error parsing regexp: invalid or unsupported Perl syntax: `(?=`",
  "error": "invalid pattern",
  "field": "lookahead"
}
```

The MCP tool adds its standard wrapper fields:

```json
{
  "detail": "error parsing regexp: invalid or unsupported Perl syntax: `(?=`",
  "error": "invalid pattern",
  "field": "lookahead",
  "ok": false,
  "status": 422
}
```

A pattern without any capture group instead returns `invalid pattern` on that field
with detail `pattern must contain at least one capture group`.

## Worked example: Cloudflare trace

This endpoint is plain-text `key=value`, not HTML or JSON. The committed fetch is
`fixtures/cloudflare-trace.txt`. Use this complete config:

```json
{
  "name": "cloudflare-trace",
  "type": "regex",
  "fields": [
    { "name": "host", "pattern": "(?m)^h=(.+)$", "required": true },
    {
      "name": "http_major",
      "pattern": "(?m)^http=http/([0-9]+)$",
      "type": "int"
    },
    {
      "name": "tls_minor",
      "pattern": "(?m)^tls=TLSv([0-9]+)\\.([0-9]+)$",
      "group": 2,
      "type": "int"
    },
    {
      "name": "warp_enabled",
      "pattern": "(?m)^warp=(on|off)$",
      "type": "bool",
      "transform": [
        {
          "op": "map",
          "values": { "on": true, "off": false },
          "strict": true
        }
      ]
    },
    {
      "name": "trace_keys",
      "pattern": "(?m)^([a-z_]+)=",
      "multiple": true
    }
  ]
}
```

The fixture returns `host: "www.cloudflare.com"`, `http_major: 2`, `tls_minor: 3`,
`warp_enabled: false`, and 16 `trace_keys`. The live endpoint's colo, IP, protocol,
and key set may vary; assert the stable fields and sane diagnostics, not every byte.

## Iterate free, verify once, then create

Use the Parseium MCP tools in this order:

1. Read the fixture once and call
   `test_parser {"config": <complete-config>, "body": <fixture-text>}`. Body mode
   performs no fetch, costs 0 credits, and should report `matched: 1, nulls: 0` for
   the four scalar fields, `matched: 16, nulls: 0` for `trace_keys`, no warnings,
   and `fetch: {"mode":"body","bytes":280}`. Fix patterns and repeat body mode.
2. Run exactly one billed production-path check (all dry-runs share a 30/min cap):
   `test_parser {"config": <complete-config>, "url":
"https://www.cloudflare.com/cdn-cgi/trace", "scrape_config":
   {"useBrowser":false}}`. This costs 1 credit. Require the same host/TLS/WARP values;
   allow `http_major` and the key count to reflect the current response.
3. Store the verified parser:

```text
create_parser {
  "name": "cloudflare-trace",
  "description": "Typed values from Cloudflare's plain-text trace response",
  "url": "https://www.cloudflare.com/cdn-cgi/trace",
  "config": { ...the same complete config above... },
  "scrape_config": {"useBrowser": false},
  "visibility": "private"
}
scrape {
  "parser_id": "p_...",
  "url": "https://www.cloudflare.com/cdn-cgi/trace"
}
```

Use `https://api.parseium.com` when an MCP client asks for the Parseium base URL; a
development deployment changes only the host.

## Avoid brittle designs

- Do not parse repeating HTML cards or rows. Regex has no list mode; separate
  `multiple` fields produce parallel arrays with no record grouping. Use
  **parseium-html-parser** list mode.
- Do not run greedy `.*` across huge spans or a 1 MB bundle. Anchor to nearby stable
  tokens and prefer negated delimiters such as `[^\r\n]+`; bound any `(?s).*?` span.
- Do not anchor to generated classes, whitespace, attribute order, or other volatile
  markup. Prefer protocol keys, assignment names, and literal delimiters.
- Do not use regex as a shortcut around a stable JSON path, CSS selector, backend API,
  or structured parser plus per-field regex transform.
