---
name: parseium-price-tracking
description: Build and operate daily competitor-price tracking with per-store parsers, one shared Parseium database table, historical snapshot keys, scheduled crons, today-versus-yesterday SQL, cost controls, and failure checks. Use for requests such as “track these products across these stores every morning.”
---

# Parseium price tracking

Turn “Track these 200 products across three stores, daily. Every morning: their
prices, yesterday's prices, one table” into a durable Parseium feed. Use
**parseium-connect** and **parseium-getting-started** first.

## Design

Create one database named `prices` and one shared table also named `prices`. Do not
make a table per store: the shared table makes the cross-store morning query direct.

Use one stored parser per store. Start each target with
**parseium-scraper-tierlist**: a store's own JSON backend is S tier; embedded JSON is
A tier; plain product HTML is B tier. Use the matching authoring skill. Keep browser
rendering for pages whose values are absent from a plain fetch; never choose a proxy.

Make every cron URL a canonical product detail page and make its parser return exactly
one row. Each row must contain:

- `store`: a stable store slug
- `title`
- `price` with `type: "float"` and `required: true`
- `currency` and `availability` when the page exposes them

Put the product URLs in each cron's `target.urls`; do not keep a second scheduler-side
copy. For 200 matched products at each of three stores, that is three targets of 200
URLs each.

## Preserve daily snapshots

Database sinks upsert. The default key is `["_url"]`, so tomorrow overwrites today.
Create the table on its first write with this key instead:

```json
{
  "mode": "database",
  "database": "prices",
  "table": "prices",
  "key": ["_url", "_scraped_at"]
}
```

`_scraped_at` is writer metadata stamped in UTC RFC3339, and metadata columns are
valid key members. This makes each scrape time an append-style snapshot. The parser
cannot reliably create a `snapshot_date`: its date type parses a value from the page,
and its transforms have no current-time operation. Derive the UTC day in SQL with
`date(_scraped_at)`.

This key assumes one row per detail-page URL. A list parser returns several rows with
the same `_url` and `_scraped_at`, so those rows would collide. It also assumes
separate snapshots land in separate UTC seconds. Daily crons satisfy that condition;
when manually testing twice, wait for the first run to finish and for the next second.

The first sink write fixes a table's unique key. If `prices` already exists with the
default key, use a new table such as `price_snapshots`; changing `key` in place is
rejected.

## Build

Run these calls through the MCP endpoint at `https://api.parseium.com/mcp`; a dev
deployment changes only the host.

Make calls in this order.

1. Create the database:

   ```json
   create_database {"name":"prices"}
   ```

2. For each store, author a complete config through the tier-list-selected skill.
   Dry-run the inline config against one real detail URL, create it, then dry-run the
   stored parser through the production path:

   ```json
   test_parser {"config":STORE_CONFIG,"url":"https://store.example/product/1","scrape_config":{"useBrowser":false}}
   create_parser {"name":"store-prices","description":"One product price per detail URL","url":"https://store.example/product/1","config":STORE_CONFIG,"scrape_config":{"useBrowser":false},"visibility":"private","idempotency_key":"store-prices-v1"}
   test_parser {"parser_id":"p_RETURNED","url":"https://store.example/product/1"}
   ```

   Require a numeric `price` sample, non-null `title` and `store`, and no required-field
   warning. Iterate selector/path changes in free body mode before the final URL test.

3. Smoke-test each stored parser on a few URLs with the historical sink. Poll the
   returned batch id with `get_job` until terminal:

   ```json
   create_batch {"parser_id":"p_RETURNED","urls":["https://store.example/product/1","https://store.example/product/2"],"sink":{"mode":"database","database":"prices","table":"prices","key":["_url","_scraped_at"]},"idempotency_key":"store-smoke-v1"}
   get_job {"id":"b_RETURNED"}
   ```

4. Verify schema, types, and metadata:

   ```json
   query_database {"database":"prices","sql":"SELECT store, title, typeof(price) AS price_type, currency, availability, _url, _scraped_at, _run_id, _job_id FROM prices ORDER BY _scraped_at DESC LIMIT 20","args":[]}
   ```

Do not scale a parser whose smoke batch has failed jobs or null required fields.
Batches over 100 URLs require a database sink; the production batches and crons here
already use one.

## Verify and consume

Run this each morning after the crons finish. It compares the latest snapshot on each
UTC day and orders the largest price drops first:

```sql
WITH daily AS (
  SELECT store, title, currency, availability, price, _url, _scraped_at,
         date(_scraped_at) AS snapshot_date,
         ROW_NUMBER() OVER (
           PARTITION BY _url, date(_scraped_at)
           ORDER BY _scraped_at DESC, _job_id DESC
         ) AS rn
  FROM prices
  WHERE date(_scraped_at) IN (date('now'), date('now', '-1 day'))
),
today AS (
  SELECT * FROM daily WHERE snapshot_date = date('now') AND rn = 1
),
yesterday AS (
  SELECT * FROM daily WHERE snapshot_date = date('now', '-1 day') AND rn = 1
)
SELECT t.store, t.title, t.currency, t.availability,
       t.price AS today_price, y.price AS yesterday_price,
       round(t.price - y.price, 2) AS price_delta,
       t._url
FROM today AS t
LEFT JOIN yesterday AS y ON y._url = t._url
ORDER BY (y.price IS NULL), price_delta ASC, t.store, t.title
LIMIT 500
```

Call it as `query_database {"database":"prices","sql":"<SQL above>","args":[]}`.
For a price-drop-only alert, insert
`WHERE y.price IS NOT NULL AND t.price < y.price` before `ORDER BY`.

Treat yesterday-without-today rows as a scrape-health signal:

```sql
WITH yesterday AS (
  SELECT DISTINCT _url, store, title
  FROM prices WHERE date(_scraped_at) = date('now', '-1 day')
),
today AS (
  SELECT DISTINCT _url
  FROM prices WHERE date(_scraped_at) = date('now')
)
SELECT y.store, y.title, y._url
FROM yesterday AS y
LEFT JOIN today AS t ON t._url = y._url
WHERE t._url IS NULL
ORDER BY y.store, y.title
LIMIT 500
```

`query_database` accepts one SQLite/libSQL statement, permits CTEs and windows, and
caps results at 500 rows or 256 KB with a 10-second timeout. The 600-URL version of
this scenario can exceed that result cap: add `WHERE t.store = ?` with `args` for one
store at a time, or use the HTTP query endpoint for the complete result.

## Operate

Create one cron per store after verification:

```json
manage_cron {"op":"create","name":"store-prices-daily","description":"Daily product price snapshots for store","schedule":"0 6 * * *","timezone":"UTC","target":{"parser_id":"p_RETURNED","urls":["https://store.example/product/1","https://store.example/product/2"]},"sink":{"mode":"database","database":"prices","table":"prices","key":["_url","_scraped_at"]},"enabled":true,"overlap":"skip"}
```

Schedule in UTC. The deployed API rejects IANA zone names (`invalid timezone
"Europe/Berlin"`), and a UTC schedule also keeps every fire inside the same
`date(_scraped_at)` UTC day that the morning query groups by.

Call `manage_cron {"op":"run_now","cron_id":"c_RETURNED"}` once for the first
backfill. Poll its returned `batch_id` with `get_job`. `overlap: "skip"` prevents a
slow run from stacking behind itself.

Limits are account-resolved. When account data is absent, the fail-closed defaults are
2 crons and a minimum interval of 86,400 seconds; a three-store design therefore needs
an account limit of at least 3. Each parser cron accepts 1–1,000 URLs.

A scheduled fire that fails before successful submission increments
`consecutive_failures`; success resets it. At 10 consecutive scheduled-fire failures,
the cron auto-disables. Manual `run_now` failures do not increment this counter. Check
`manage_cron {"op":"get","cron_id":"c_..."}` for `enabled: false` and the count;
check `op: "runs"` for repeated `state: "failed"`. Selector drift that still submits
successfully may not auto-disable, so keep the stale-row query.

## Cost: 200 products × 3 stores

At one URL per product/store and 30 days per month:

| Tier/fetch mode                 | Credits/URL | Daily: 600 URLs | 30-day month |
| ------------------------------- | ----------: | --------------: | -----------: |
| S, A, or B; plain fetch         |           1 |             600 |       18,000 |
| Browser tier; default rendering |           5 |           3,000 |       90,000 |

Moving all three stores from browser rendering to S/A/B saves 2,400 credits/day and
72,000 credits/month. Database sink writes add no scrape credits; each successful
`query_database` call costs 1 credit.

## Recover failures

| Signal                                              | Likely cause                                                                | Action                                                                                                                                          |
| --------------------------------------------------- | --------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| `enabled: false`, count 10, failed fire states      | Target deleted, credits/capacity unavailable, or another submission failure | Fix the submission cause, then re-dry-run the stored parser with `test_parser {"parser_id":"p_...","url":"one target URL"}` before re-enabling. |
| One store missing today; other stores current       | Store outage, blocked URLs, or parser drift                                 | Inspect that cron's `runs`, poll its batch, URL-test the stored parser, then repair the full parser config.                                     |
| Rows stale but cron still enabled                   | Jobs failed after submission or optional selectors drifted                  | Use the stale query, inspect batch counts, and make `price`/`title` required.                                                                   |
| Sink says `quota_exceeded` or database is read-only | The usage refresh found total storage at or above the account limit         | Queries still work. Delete/export old data or raise the limit; wait for usage refresh before resubmitting.                                      |
