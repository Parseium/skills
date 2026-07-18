---
name: parseium-browser-scraping
description: Prove, author, and verify Parseium browser-rendered `json` or `html` parsers for genuinely client-only data, including rendered JSON discovery, data-ready waits, local DOM capture, free body-mode iteration, delayed-render diagnostics, and 403/429 classification. Use only after parseium-scraper-tierlist rules out the prebuilt catalog, a replayable backend API, raw embedded JSON, and server-rendered HTML.
---

# Parseium browser scraping

Treat browser mode as the last resort. It runs the fetch on managed browser
infrastructure, costs 5 credits per URL, takes seconds, and uses scarcer browser
concurrency. Prefer every rung in **parseium-scraper-tierlist** above it.

## Install the recon runtime

```sh
npm install -g @playwright/cli@latest
playwright-cli --help   # verify
```

Run every recon command from one working directory. Session state lives in that
directory's `./.playwright-cli/`; use `--session NAME` to isolate simultaneous work.
Never print a full DOM into context.

## Pass all four gates

Require **all** of these before setting `useBrowser: true`:

1. Prove the values or repeating items are absent from a healthy raw fetch. Run
   `compare-raw-vs-dom.sh` from **parseium-scraper-tierlist**; require rendered
   matches and zero relevant raw matches. A plain `curl` search is a useful second
   check.
2. Prove no usable JSON is embedded in that raw fetch. Run `find-json-blobs.sh`;
   any relevant row with `in_raw_fetch: true` belongs in **parseium-json-parser**.
3. Prove no backend JSON request can be replayed. Run `list-json-requests.sh`, then
   replay promising rows without the browser; a standalone JSON response belongs in
   **parseium-api-parser**.
4. Re-check the frozen prebuilt catalog in **parseium-scraper-tierlist**. A catalog
   match wins without a parser.

A 403 or 429 fails the "healthy raw fetch" premise; it is not evidence that
rendering is needed. Re-check the catalog and the whole tier ladder. If every data
source gate still fails, the user-visible fetch-fingerprint lever is
`useBrowser: true` at 5 credits.

## Configure only the public surface

Put `scrape_config` on `create_parser` and full-replace it with `update_parser`:

| Field            | Type                        | Use                                                                 |
| ---------------- | --------------------------- | ------------------------------------------------------------------- |
| `useBrowser`     | boolean                     | Render JavaScript when every gate passed.                           |
| `waitSeconds`    | integer seconds             | Fixed settle time; use only when no stable data selector exists.    |
| `waitForBrowser` | CSS selector string         | Wait for data readiness; prefer this over a guessed fixed duration. |
| `proxy`          | exists; leave it at default | Do not select or escalate it.                                       |

Unknown fields and wrong types are rejected. Use non-negative whole seconds in
`waitSeconds`; the runtime reads it as an integer. `test_parser.scrape_config`
replaces the stored fetch settings for that dry-run. `create_batch.scrape_config`
merges an override for that batch. The `scrape` tool has no per-call override.

URL-mode dry-runs bill exactly like execution, including a billable fetch failure.
With browser mode, budget 5 credits for every attempted URL and every URL-mode test.

## Prefer rendered structure over rendered selectors

Probe the rendered page before writing CSS fields:

```sh
scripts/find-json-blobs-rendered.sh [--session NAME] <url>
```

A strict blob or assignment inserted only after rendering is D tier: author a
`json` parser with `useBrowser: true`. The browser returns rendered HTML to the same
extractor dispatcher, so `json_source.selector` and `json_source.pattern` work exactly
as they do on raw HTML. Use **parseium-json-parser** for paths and patterns. Only use
an `html` parser when the rendered DOM has the data but no rendered structured source
does; browser plus selectors is the brittle F-tier fallback.

## Choose a data-ready wait

Wait for the data container—often the exact `item_selector`—not a spinner, shell, or
loading indicator. Time candidates in one navigation:

```sh
scripts/wait-candidates.sh [--session NAME] <url> '<candidate>' ['<candidate>'...]
# {"candidates":[{"selector":".result","found":true,"ms":2410}],"elapsed_ms":2410}
```

Choose the earliest selector whose presence means extractable data exists and stays
stable across several pages. A too-early snapshot is a successful fetch followed by
zero extraction, not necessarily a fetch error. The real HTML list-mode diagnostic is:

```json
{
  "ok": true,
  "fetch": { "mode": "body", "bytes": 6014 },
  "items_matched": 0,
  "fields": {
    "author": { "matched": 0, "nulls": 0, "sample": [] },
    "quote": { "matched": 0, "nulls": 0, "sample": [] },
    "tags": { "matched": 0, "nulls": 0, "sample": [] }
  },
  "warnings": ["item_selector matched 0 items"],
  "data_sample": { "items": [] },
  "credits_used": 0
}
```

A browser URL-mode attempt has the same extraction diagnostic but reports browser
fetch metadata and `credits_used: 5`.

## Capture once and iterate free

Capture the data-ready DOM once:

```sh
scripts/dump-rendered.sh [--session NAME] <url> '<data-selector>'
# /absolute/path/rendered-....html
# {"bytes":9176,"title":"Quotes to Scrape","wait_selector_found":true}
```

Read that file locally and iterate with
`test_parser {"config":<complete-config>,"body":"<rendered HTML>"}`. Body mode does
not fetch, costs 0 credits, and can be repeated until counts, nulls, samples, and
warnings are correct. Then run one billed URL-mode confirmation.

## Worked delayed-render example

Use `https://quotes.toscrape.com/js-delayed/` to exercise the wait mechanics. Its raw
HTTP 200 body has zero `.quote` nodes, while `.quote` appears roughly five seconds
after client code runs. The gate correctly catches a better source, however:

```json
{
  "network_json": [],
  "raw_quote_nodes": 0,
  "embedded": {
    "kind": "window_assign",
    "var": "data",
    "bytes": 4621,
    "in_raw_fetch": true
  }
}
```

Therefore use a fetch-only `json` parser for this site in production. Continue below
only as a controlled browser-wait demonstration; do not cite this fixture as proof
that the site needs rendering.

```sh
scripts/wait-candidates.sh https://quotes.toscrape.com/js-delayed/ '.container' '.quote'
scripts/dump-rendered.sh https://quotes.toscrape.com/js-delayed/ '.quote'
```

The bundled data-ready dump is `fixtures/quotes-js-delayed-rendered.html`. Exercise
this complete F-tier config against it:

```json
{
  "type": "html",
  "item_selector": ".quote",
  "fields": [
    { "name": "quote", "selector": ".text", "required": true },
    { "name": "author", "selector": ".author", "required": true },
    { "name": "tags", "selector": ".tags .tag", "multiple": true }
  ]
}
```

Body mode must return `items_matched: 10`; `quote` and `author` each match 10 with
zero nulls, `tags` matches 30, and warnings are empty. Then confirm the browser path:

```text
test_parser {
  "config": <complete-config-above>,
  "url": "https://quotes.toscrape.com/js-delayed/",
  "scrape_config": {"useBrowser":true,"waitForBrowser":".quote"}
}
```

Require the same counts and `credits_used: 5`. Store the exact tested settings:

```text
create_parser {
  "name": "quotes-js-delayed-browser",
  "description": "Delayed client-rendered quote cards; browser wait demonstration",
  "url": "https://quotes.toscrape.com/js-delayed/",
  "config": <complete-config-above>,
  "scrape_config": {"useBrowser":true,"waitForBrowser":".quote"},
  "visibility": "private"
}
```

For a batch of `N` URLs, reserve `5 × N` credits; for example, 40 URLs reserve 200.
Use `create_batch.scrape_config` only for an intentional per-batch wait override.
Use `https://api.parseium.com` as the API base URL; a development deployment changes
only the host.
