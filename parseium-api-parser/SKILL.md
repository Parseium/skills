---
name: parseium-api-parser
description: "Turn a site's own backend JSON API into a stored Parseium `api` parser: discover JSON XHR/fetch requests, prove a plain GET replay, author gjson paths and list-mode records, iterate free in body mode, verify once against the production fetch path, then create, scrape, or batch it. Use after parseium-scraper-tierlist identifies an S-tier API candidate."
---

# Author an S-tier API parser

Turn the candidate from **parseium-scraper-tierlist** into a reusable `api` parser.
Parseium fetches the raw JSON and evaluates gjson paths—no HTML, no browser, normally
1 credit per URL. Use the Parseium MCP tools connected at
`https://api.parseium.com/mcp` (a dev deployment changes only the host).

## Prerequisite: playwright-cli

Discovery uses playwright-cli. Install and verify it if needed:

```sh
npm install -g @playwright/cli@latest
playwright-cli --help
```

Run browser recon from one working directory: sessions live in
`./.playwright-cli/`. Use `--session NAME` to isolate parallel work.

## 1. Capture the data request

Open the real site, then capture after the interaction that fires the data request:

```sh
scripts/capture-api-candidates.sh [--session NAME] <page-url> \
  "() => document.querySelector('button.next')?.click()"
# [{"url":"https://site/api?...","method":"GET","status":200,"bytes":48231}]
```

Omit the interaction to capture a reload. Search submit, pagination, filters, or
infinite-scroll triggers expose requests absent from the initial load. Inspect the
largest plausible JSON response first; never print a response body or full page into
context.

## 2. Prove standalone replay

Replay the candidate without cookies or browser headers:

```sh
scripts/replay-check.sh '<candidate-api-url>'
# {"status":200,"content_type":"application/json",…,"is_json":true,"top_keys":[…]}
```

`status: 200` plus `is_json: true` confirms S tier. Parseium `api` parsers currently
issue a **plain GET only**. They cannot declare auth headers, cookies, or a POST body.
If capture shows POST/auth, look for a GET-equivalent endpoint first—Algolia-backed
sites commonly expose one. Otherwise stop and tier down with
**parseium-scraper-tierlist**.

The parser stores only how to extract. The endpoint URL remains an input to `scrape`
or `create_batch`, so preserve and vary search, locale, cursor, and page parameters.

## 3. Save once; probe paths locally

Capture one representative body and keep all authoring local:

```sh
curl -sS '<candidate-api-url>' > response.json
scripts/probe-gjson.sh response.json 'hits.#' 'hits.0.title' 'hits.#.objectID'
```

The probe supports the authoring subset: dot paths (`a.b`), integer indexes
(`items.0.id`), `#` count, `#.field` fan-out, and escaped literal dots
(`metadata.build\.version`). It is a local approximation, not gjson itself; it omits
queries and modifiers. `test_parser` body-mode is the authoritative gjson check and
costs 0 credits.

## gjson shape and field behavior

- Flat mode has no `item_path`; each field path starts at the response root. A fan-out
  such as `items.#.id` returns an array.
- List mode sets `item_path` to an array path. Parseium emits
  `{"items":[{…},{…}]}` and evaluates every field path relative to one item. Prefer
  this for database rows.
- A missing/null path yields `null`; paths do not fail a scrape. Set `required: true`
  when a null must mark the record as an extraction error. `default` substitutes a
  value but diagnostics still count the source as null.
- With no transforms and no explicit `type`, native gjson values pass through: whole
  numbers become `int64`, fractional numbers `float64`, and booleans remain booleans.
  Adding either a transform or `type` uses the string pipeline, then converts.

Types: `string`, `int`, `float`, `bool`, or `date` (`layout` required; `timezone`
optional). Conversion failure becomes null plus a warning.

| Transform          | Use                                                   |
| ------------------ | ----------------------------------------------------- |
| `trim` / `no_trim` | trim is automatic; `no_trim` opts out                 |
| `normalize_ws`     | collapse internal whitespace                          |
| `regex`            | take a capture `group` (default 1)                    |
| `replace`          | regex replace-all with `with`                         |
| `map`              | map raw strings; `strict: true` nulls unmapped values |
| `resolve_url`      | resolve a relative URL against the fetched URL        |

`resolve_url` is useful when an API returns relative links. Body-mode has no fetched
URL, so verify that transform in the final URL-mode run.

## 4. Iterate free, then store

Use this exact order:

1. Call `test_parser` with the complete inline `config` and saved JSON as `body`.
2. Fix paths/types until `items_matched` is sane, every required field has
   `nulls: 0`, samples are correct, and warnings are clean. Repeat freely: 0 credits.
3. Call `test_parser` with the same config and `url` **exactly once**. This is billed
   like a scrape (plain fetch/default = 1 credit) and subject to the 30/min cap. It
   proves the production GET path.
4. Only then call `create_parser`, followed by `scrape` or `create_batch`.

Do not spend URL-mode calls while editing paths.

## Worked example: Hacker News Algolia

The Hacker News search UI at `https://hn.algolia.com` fires XHR to its JSON API.
Capture a search, then replay a small paginated form:

```sh
scripts/capture-api-candidates.sh --session hn \
  'https://hn.algolia.com/?query=web%20scraping&page=0'
API_URL='https://hn.algolia.com/api/v1/search?query=web%20scraping&tags=story&hitsPerPage=3&page=0'
scripts/replay-check.sh "$API_URL"
curl -sS "$API_URL" > response.json
scripts/probe-gjson.sh response.json 'hits.#' 'hits.0.title' 'hits.#.objectID'
```

Author list mode so each hit is one record:

```json
{
  "type": "api",
  "item_path": "hits",
  "fields": [
    { "name": "title", "path": "title" },
    { "name": "url", "path": "url" },
    { "name": "author", "path": "author" },
    { "name": "points", "path": "points", "type": "int" },
    { "name": "object_id", "path": "objectID" }
  ]
}
```

Load `response.json` and pass its contents as the `body` value—do not paste it into
conversation context:

```json
test_parser {"config": <config-above>, "body": <response.json-as-string>}
```

The checked-in `fixtures/sample-response.json` produces the essential diagnostics:

```json
{
  "ok": true,
  "fetch": { "mode": "body", "bytes": 4259 },
  "items_matched": 3,
  "fields": {
    "title": { "matched": 3, "nulls": 0 },
    "url": { "matched": 3, "nulls": 0 },
    "author": { "matched": 3, "nulls": 0 },
    "points": { "matched": 3, "nulls": 0, "sample": [1057, 1040] },
    "object_id": { "matched": 3, "nulls": 0 }
  },
  "warnings": [],
  "credits_used": 0
}
```

After diagnostics are clean, make the only billed dry-run:

```json
test_parser {"config": <config-above>, "url": "https://hn.algolia.com/api/v1/search?query=web%20scraping&tags=story&hitsPerPage=3&page=0"}
```

Then store and execute:

```json
create_parser {"name":"hn-algolia-stories","description":"HN story search hits as typed list records","url":"https://hn.algolia.com/api/v1/search?query=web%20scraping&tags=story&hitsPerPage=3&page=0","config":<config-above>,"scrape_config":{"useBrowser":false},"visibility":"private","idempotency_key":"hn-algolia-stories-v1"}
scrape {"parser_id":"p_…","url":"https://hn.algolia.com/api/v1/search?query=golang&tags=story&hitsPerPage=20&page=0"}
```

For pages `0..N`, generate the inline URL list locally by changing only `page`, then:

```json
create_batch {"parser_id":"p_…","urls":["https://hn.algolia.com/api/v1/search?query=golang&tags=story&page=0","https://hn.algolia.com/api/v1/search?query=golang&tags=story&page=1"]}
```

Extend the array through `page=N`; the stored parser remains unchanged.

## Diagnose failures

| Symptom                                                       | Meaning / action                                                                                                          |
| ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| Bare replay returns 401/403                                   | Endpoint requires session state. Look for a public GET equivalent; otherwise tier down via **parseium-scraper-tierlist**. |
| Capture is POST or needs auth headers                         | Unsupported by `api` GET-only fetching. Find its GET route (especially Algolia) or tier down.                             |
| `is_json: false` or body-mode returns 422 `invalid JSON body` | The endpoint returned HTML/error content; correct the candidate or required query parameters.                             |
| `item_path matched 0 items` / null fields                     | Inspect top keys and probe paths relative to the selected item; do not spend another URL-mode call.                       |
| Body-mode is clean but URL-mode fields are null               | Production encountered a geo/bot wall. Hand off to **parseium-browser-scraping**.                                         |

Never choose or escalate proxies. Keep the production-path evidence and hand off by
skill name when S tier does not hold.
