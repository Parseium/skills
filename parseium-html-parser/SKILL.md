---
name: parseium-html-parser
description: Author and verify Parseium v2 `html` parsers for server-rendered HTML using compact CSS/XPath recon, typed fields, transforms, and dry-run diagnostics. Use after parseium-scraper-tierlist proves the needed content exists in a plain fetch; covers list/flat configs, selector debugging, free body-mode iteration, and the final production-path check.
---

# Parseium HTML parser

Build a reusable `html` parser when **parseium-scraper-tierlist** proves the values are
in server-rendered HTML. A plain fetch with the default rendering mode costs 1
credit/URL.

## Prerequisite: playwright-cli

```sh
npm install -g @playwright/cli@latest
playwright-cli --help   # verify
```

Run everything from one working directory — session state lives in
`./.playwright-cli/`. Use `--session NAME` to isolate simultaneous recons.

## Discover without dumping the page

Never put a full snapshot or full page HTML into context. Keep this loop to compact
evidence:

1. Open the page: `playwright-cli open <url>`.
2. Dump exactly one representative repeating item:
   `scripts/dump-item.sh [--session NAME] 'article.product_pod'`.
3. If a known visible value is hard to locate, reverse-search it:
   `scripts/find-selectors.sh [--session NAME] [--contains] '["value"]'`.
4. Verify every candidate in one browser evaluation:
   `scripts/verify-selectors.sh [--session NAME] --item 'article.product_pod' '<fields-json>'`.
   Omit `--item` for a detail page/flat parser.
5. Probe pagination once: `scripts/next-page.sh [--session NAME]`.

`fields-json` is `[{
"name","selector","attr"?}]`. Verification prints
`{item_count,per_field:{name:{matched,nulls,sample}}}`; `sample` has at most two
values. Compare `per_field` directly with the server dry-run's `fields` object.
Server diagnostics also report `total_bytes`, `max_value_bytes`, and
`sample_bytes`; these are the original UTF-8 value sizes even when `sample` is
truncated.

Good list selectors produce a sane `item_count`, zero `nulls`, and representative
samples for every field. Select within each item, not from the document root.

## Author the v2 config

Use `item_selector` for list mode: every match becomes one record under `items` and
each field selector is scoped to that item's descendants. Omit it for flat mode:
each field returns its first match, or all matches when `multiple` is true.

HTML field keys:

| Key                  | Meaning                                                                                                                            |
| -------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `selector`           | Required CSS or XPath selector.                                                                                                    |
| `selector_type`      | `css` by default; or `xpath`. Under an XPath `item_selector`, XPath fields must be relative and start with `.`, normally `.//...`. |
| `attr`               | Omit for text; `html` for inner HTML; otherwise an attribute name such as `href` or `class`.                                       |
| `multiple`           | `true` returns every match as an array; transforms, typing, and default apply per element.                                         |
| `type`               | `string` (default), `int`, `float`, `bool`, or `date`. Conversion follows transforms; failure becomes null plus a warning.         |
| `layout`, `timezone` | `date` requires a Go layout, e.g. `2006-01-02`; timezone is optional and must be an IANA name. Dates output UTC RFC3339 strings.   |
| `required`           | A null marks that record as an extraction error and appears in warnings.                                                           |
| `default`            | Substitute this value when extraction or conversion resolves to null.                                                              |
| `transform`          | Ordered operations applied before typing.                                                                                          |

Transforms match the current implementation exactly:

| Operation      | Arguments and behavior                                                                                                                                                                    |
| -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `trim`         | Strip surrounding whitespace. An implicit final trim runs even with no transform list.                                                                                                    |
| `no_trim`      | Disable the implicit final trim and preserve the raw text/HTML/attribute read. An explicit `trim` elsewhere still runs in its position.                                                   |
| `normalize_ws` | Collapse runs of spaces, tabs, CR, and LF to one space, then trim.                                                                                                                        |
| `regex`        | `pattern`, optional `group` (default 1), optional `flags` (`i` enables case-insensitive matching). HTML applies only the first regex, before non-regex operations; no match becomes null. |
| `replace`      | `pattern`, `with`, optional `flags` (`i` is case-insensitive). Go-regexp replace-all.                                                                                                     |
| `map`          | Non-empty `values` lookup; mapped values become strings before typing. `strict` defaults false, so unmapped values pass through; true makes them null.                                    |
| `resolve_url`  | Resolve a relative value against the fetched page URL. Body-mode tests have no page URL, so relative values remain relative there.                                                        |

Typing recognizes decimal integers/floats; booleans accept `true/1/yes` and
`false/0/no` case-insensitively. Put the single `regex` first; remaining non-regex
operations run in the order written.

### Item-root limitation

Item-root extraction is not implemented. Every HTML field still requires a selector.
`:scope` returns `422 invalid selector` with
`unknown pseudoclass or pseudoelement :scope`; `selector: "."` returns
`expected identifier, found EOF instead`. Do not use `from: "item"`.
When the wanted attribute is on the repeating node itself (especially an `<a>`),
choose a higher `item_selector` so the anchor is a descendant, then target that anchor
from the field—as the book example targets `h3 a` inside `article.product_pod`.

### Validation that returns 422

- Config JSON must be at most 64 KB and contain 1–64 fields.
- Field names become SQL columns: each must be unique and match
  `[a-zA-Z_][a-zA-Z0-9_]{0,47}`.
- Every CSS/XPath selector must compile; XPath fields under an XPath item selector
  must be relative as described above.
- Unknown keys, field types, transforms, invalid regexes, date fields without a
  layout, and empty `map.values` are also rejected.

Nulls are otherwise not failures: a wrong optional selector returns null (or `[]` for
`multiple`). Always inspect diagnostics.

### Compatibility check for optional XPath fields

Current servers return a genuinely empty result for absent XPath selectors. Older
builds can accidentally read the containing item or whole document when optional
XPath text/HTML selectors match nothing. Treat a `test_parser` response that lacks
`total_bytes` and `max_value_bytes` as an older build: use CSS for optional fields,
including scalar fields, and normalize a legacy CSS `multiple` null to `[]` in the
consumer. Do not rely on absent XPath attribute tests—the old behavior can appear
correct only because the fallback node lacks that attribute.

If `max_value_bytes` approaches the fetched body's `fetch.bytes`, fix selector scope
before creating the parser. A large-field warning is a failed preflight unless the
field intentionally extracts most of the document.

## Worked example: books.toscrape.com

Recon the exact selectors:

```sh
playwright-cli open https://books.toscrape.com/
scripts/dump-item.sh 'article.product_pod'
scripts/verify-selectors.sh --item 'article.product_pod' '[{"name":"title","selector":"h3 a","attr":"title"},{"name":"url","selector":"h3 a","attr":"href"},{"name":"price","selector":".price_color"},{"name":"rating","selector":"p.star-rating","attr":"class"},{"name":"availability","selector":".availability"}]'
scripts/next-page.sh
```

Use this complete config:

```json
{
  "name": "books-list",
  "type": "html",
  "item_selector": "article.product_pod",
  "fields": [
    { "name": "title", "selector": "h3 a", "attr": "title", "required": true },
    {
      "name": "url",
      "selector": "h3 a",
      "attr": "href",
      "required": true,
      "transform": [{ "op": "resolve_url" }]
    },
    {
      "name": "price",
      "selector": ".price_color",
      "type": "float",
      "required": true,
      "transform": [
        { "op": "regex", "pattern": "([0-9.,]+)" },
        { "op": "replace", "pattern": ",", "with": "" }
      ]
    },
    {
      "name": "rating",
      "selector": "p.star-rating",
      "attr": "class",
      "type": "int",
      "transform": [
        { "op": "regex", "pattern": "star-rating (\\w+)" },
        {
          "op": "map",
          "values": { "One": 1, "Two": 2, "Three": 3, "Four": 4, "Five": 5 }
        }
      ]
    },
    {
      "name": "availability",
      "selector": ".availability",
      "transform": [{ "op": "normalize_ws" }]
    }
  ]
}
```

This keeps the canonical rating class → integer map and resolves each relative book
URL. The fixture bundled with this skill is `fixtures/books-list.html`.

## Test rich and sparse fixtures, then verify once

Use the Parseium MCP tools in this order:

1. Build or capture two representative fixtures for the parser:
   - a **rich** record/page containing every optional section and at least one value
     for every repeated field;
   - a **sparse** record/page with optional sections absent, including services,
     portfolios, social links, ratings, displayed reviews, or analogous fields.
     The bundled `fixtures/optional-sections-rich.html` and
     `fixtures/optional-sections-sparse.html` are a compact contract example; use
     target-specific fixtures for production parsers.
2. Call `test_parser` in free body mode against the rich fixture. Require expected
   values and arrays, sane byte counts, and no warnings.
3. Call the identical config against the sparse fixture. Require every absent scalar
   to be `null` or its declared default and every absent `multiple` field to be
   exactly `[]`. Require `matched: 0`, no unexpected large values, and no value
   derived from inline scripts or containing sections.
4. For the bundled books example, read its fixture once and call
   `test_parser {"config": <complete-config>, "body": <fixture-HTML>}`. This costs
   0 credits. Fix selectors/transforms and repeat body mode freely until
   `items_matched: 20`, every field has `matched: 20, nulls: 0`, samples are typed,
   and warnings are empty. Expect `url` to remain relative in body mode.
5. Run exactly **one** billed production-path check (30/min cap):
   `test_parser {"config": <complete-config>, "url": "https://books.toscrape.com/", "scrape_config": {"useBrowser": false}}`.
   This costs 1 credit and is ground truth; confirm absolute URLs and the same counts.
6. Call `create_parser` with `name`, required `description`, canonical `url`, the
   complete `config`, `scrape_config: {"useBrowser": false}`, and `visibility`.
   Save the returned parser id.
7. Call `scrape {"parser_id": "p_...", "url": "https://books.toscrape.com/"}`.

## Caveat — browser DOM is not fetched HTML

playwright-cli sees a JS-rendered DOM; the 1-credit fetch sees response HTML. Lazy
images may expose `data-src` only in raw HTML, while JavaScript or hydration can add
classes and attributes that the fetch never sees. Browser-perfect selectors can
therefore be wrong in production. The single billed URL-mode dry-run is ground truth.

If it returns zero matches on HTTP 200, suspect client-side rendering. Go back to
**parseium-scraper-tierlist** and run its embedded-JSON and backend-API probes; do not
enable browser mode first. If the fetch is blocked with 403/429, hand off to
**parseium-browser-scraping**.
