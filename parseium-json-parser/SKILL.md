---
name: parseium-json-parser
description: Author and verify Parseium `json` parsers for strict JSON embedded in server-rendered HTML, including Next.js `__NEXT_DATA__`, JSON-LD, framework state scripts, and `window.*` or `var` assignments. Use when the target data exists in a raw fetch as a script blob and stable gjson paths are preferable to CSS selectors.
---

# Parseium embedded-JSON parser

Extract server-rendered state with a fetch-only `json` parser. This is A tier: 1
credit per URL, no JavaScript execution, and paths that usually survive HTML redesigns.
Use **parseium-scraper-tierlist** first when the extraction source is not yet proven.

## Gate on the raw fetch

The blob must exist in the response that `curl` sees. A browser DOM is not evidence
that a 1-credit fetch receives it.

```sh
URL='https://www.nike.com/w/shoes-y7ok'
UA='Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/126.0 Safari/537.36'
curl -sSL --compressed -A "$UA" "$URL" -o /tmp/page.html
scripts/find-json-blobs.sh "$URL"
```

A row from this curl-only script proves `in_raw_fetch: true` → continue here. A blob
seen only after JavaScript runs is `in_raw_fetch: false` → hand back to
**parseium-scraper-tierlist**: use the backing API if available, otherwise D tier.
For a blocked or geo-walled raw fetch, use **parseium-browser-scraping**.

## Where blobs hide

| Source               | Locator                                         | Note                                                                  |
| -------------------- | ----------------------------------------------- | --------------------------------------------------------------------- |
| Next.js pages router | `script#__NEXT_DATA__`                          | Usually strict hydration JSON                                         |
| JSON-LD              | `script[type="application/ld+json"]`            | Often the cheapest product, price, or review source on commerce pages |
| Framework state      | named `application/json` scripts                | Inspect top keys before choosing paths                                |
| Inline assignment    | `window.__STATE__ = {...}` / `var data = [...]` | Use `pattern`, not `selector`                                         |

JSON-LD pages often contain several matching scripts. A selector reads the first;
prefer a unique attribute, or a pattern anchored by `@type` or nearby markup.

## Keep blobs out of context

Use the bundled scripts; never print a page or megabyte blob into the conversation.

```sh
# Save the chosen blob. OUT defaults to ./blob.json.
scripts/extract-blob.sh /tmp/page.html 'script#__NEXT_DATA__' --out /tmp/blob.json

# See only its top-level shape, then locate a known value.
scripts/json-paths.sh /tmp/blob.json
scripts/json-paths.sh /tmp/blob.json 'Air Max'
```

`find-json-blobs.sh` prints `locator`, byte count, strict-JSON status, up to eight top
keys, and a capture-group pattern hint for assignments. `json-paths.sh` caps matches
at 20 and adds `array_hint` with `#` for a repeating array. `extract-blob.sh --help`
lists its deliberately small selector and regex surface.

## Author the config

Set exactly one `json_source` member:

```json
{ "selector": "script#__NEXT_DATA__" }
```

The selector's first matched element contributes its text. For an assignment, capture
only the strict JSON value in group 1:

```json
{ "pattern": "(?s)window\\.__STATE__\\s*=\\s*(\\{.*?\\})\\s*;" }
```

Use gjson paths: `a.b.0.c` for a concrete array element, `items.#.id` for fan-out,
and `literal\\.dot` for a dot inside a key. In list mode, `item_path` must resolve to
an array; every field path is relative to one item. `|@flatten` is useful when state
groups products into nested arrays.

Field controls:

- `type`: `string`, `int`, `float`, `bool`, or `date` (`layout`, optional `timezone`).
- `transform`: ordered `trim`, `no_trim`, `normalize_ws`, `regex`, `replace`, `map`,
  or `resolve_url` operations.
- `required: true`: report record-level nulls; `default`: substitute a null.
- Arrays returned by a gjson field path are processed element by element.

Native passthrough matters: with no transforms and no explicit `type`, a JSON value
stays native—whole numbers become `int64`, fractional numbers `float64`, and booleans
remain booleans. Adding either transforms or a type runs the string pipeline first,
then converts to the requested type.

## Worked selector example: Nike Next.js products

IMDb returns an empty HTTP 202 response from the authoring environment, so use this
real Next.js product listing. Its raw response contains `script#__NEXT_DATA__`.

```json
{
  "type": "json",
  "json_source": { "selector": "script#__NEXT_DATA__" },
  "item_path": "props.pageProps.initialState.Wall.productGroupings.#.products|@flatten",
  "fields": [
    { "name": "title", "path": "copy.title", "required": true },
    { "name": "sku", "path": "productCode" },
    { "name": "price", "path": "prices.currentPrice", "type": "float" },
    { "name": "currency", "path": "prices.currency" },
    {
      "name": "discount_pct",
      "path": "prices.discountPercentage",
      "type": "int"
    },
    {
      "name": "url",
      "path": "pdpUrl.url",
      "transform": [{ "op": "resolve_url" }]
    }
  ]
}
```

Iterate for free with the saved raw page:

```json
test_parser {
  "config": {"type":"json","json_source":{"selector":"script#__NEXT_DATA__"},"item_path":"props.pageProps.initialState.Wall.productGroupings.#.products|@flatten","fields":[{"name":"title","path":"copy.title","required":true},{"name":"sku","path":"productCode"},{"name":"price","path":"prices.currentPrice","type":"float"},{"name":"currency","path":"prices.currency"},{"name":"discount_pct","path":"prices.discountPercentage","type":"int"},{"name":"url","path":"pdpUrl.url","transform":[{"op":"resolve_url"}]}]},
  "body": "<contents of /tmp/page.html>"
}
```

Require `ok: true`, a sane `items_matched`, zero unexpected nulls, and diagnostics
like `fetch.json_source: {"found":true,"bytes":477162}`. Fix paths and repeat in
body mode: it costs 0 credits and does not fetch.

At the end, run exactly one production-path dry-run (billed, 30/min cap):

```text
test_parser {
  "config": { ...the same complete config above... },
  "url": "https://www.nike.com/w/shoes-y7ok",
  "scrape_config": {"useBrowser": false}
}
```

If that succeeds, store and execute it:

```text
create_parser {
  "name": "nike-shoes-next-data",
  "description": "Typed products from server-rendered Next.js state",
  "url": "https://www.nike.com/w/shoes-y7ok",
  "config": { ...the same complete config above... },
  "scrape_config": {"useBrowser": false},
  "visibility": "private"
}
scrape {"parser_id":"p_...","url":"https://www.nike.com/w/shoes-y7ok"}
```

Use `https://api.parseium.com` when an MCP client asks for the Parseium base URL; a
development deployment changes only the host.

## Pattern example: quotes.toscrape

The whole script is JavaScript because it ends with more statements; capture only the
strict JSON array before the assignment semicolon:

```json
{
  "type": "json",
  "json_source": { "pattern": "(?s)var\\s+data\\s*=\\s*(\\[.*?\\])\\s*;" },
  "item_path": "@this",
  "fields": [
    { "name": "author", "path": "author.name", "required": true },
    { "name": "quote", "path": "text" },
    { "name": "tags", "path": "tags" },
    { "name": "tag_count", "path": "tags.#", "type": "int" }
  ]
}
```

Target: `https://quotes.toscrape.com/js/`. A selector for the inline script would
include `var data =` and trailing `;`, so the selected text would not be valid JSON.

## Failures to classify

| Symptom                                                              | Meaning and next action                                                                                       |
| -------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| Blob in rendered DOM, absent from raw fetch                          | Client-rendered: `in_raw_fetch: false`; return to **parseium-scraper-tierlist** for the backing API or D tier |
| Assignment capture includes `;` or later code                        | Tighten group 1 to the balanced `{...}`/`[...]` value                                                         |
| Captured value contains `undefined`, comments, or single-quoted keys | It is JavaScript, not JSON; seek a strict sub-value or another source                                         |
| JSON-LD selector reads the wrong object                              | Multiple tags matched; use a unique selector or anchored pattern                                              |
| `item_path matched 0 items`                                          | The path is missing, not an array, or escaped incorrectly; rerun `json-paths.sh`                              |
| Fields are null while items match                                    | Field paths are not relative to each item, or the page shape changed                                          |
| Raw fetch is blocked                                                 | Hand off to **parseium-browser-scraping**                                                                     |

A missing selector, missing capture, or invalid captured JSON returns billed URL-mode
status 422. The core envelope fields are:

```json
{
  "ok": false,
  "error": "json_source not found",
  "field": "json_source",
  "detail": "json_source not found: ...",
  "fetch": { "json_source": { "found": false, "bytes": 0 } },
  "credits_used": 1
}
```

That is why blob discovery and all path iteration happen against one saved raw body
before the single URL-mode check.
