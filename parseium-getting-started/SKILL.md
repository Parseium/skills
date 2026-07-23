---
name: parseium-getting-started
description: Use the Parseium MCP server after connection — a hosted scrape→parse→store runtime. Covers all 17 tools, the credit model, and the core create → test → scrape workflow, plus batches, SQL databases, crons, and workflows. Use parseium-connect first for client setup; the per-type parser authoring skills build on this one.
---

# Parseium: getting started

Parseium is a hosted scrape-and-parse runtime you drive over MCP. You store **parsers**
(declarative extraction configs), then execute them against URLs — one at a time
(`scrape`), in queued **batches**, on **cron** schedules, or as multi-stage
**workflows**. Results come back inline or are upserted into your hosted SQL
**database**. For common platforms (Instagram, TikTok, YouTube, Reddit, LinkedIn,
Zillow, Indeed, App Store) there are **prebuilt APIs** that need no parser at all.

## Before you start

Connect the client with **parseium-connect** first. The production endpoint is
`https://api.parseium.com/mcp` over Streamable HTTP. Interactive clients should use
browser OAuth; API keys remain available for unattended automation. Every operation,
including tool discovery, requires one of those credentials.

Everything executes in your account context: you only ever see your own resources,
and a missing resource and someone else's resource are the same `404`.

## Tools

**Parser authoring** (the hot loop):

- `list_parsers` — your parsers, metadata only.
- `get_parser (parser_id)` — one parser incl. config.
- `create_parser (name, description*, url, config*, scrape_config, visibility, idempotency_key)` — `description` is required; `url` is the canonical example page.
- `update_parser (parser_id*, description*, name, url, config, scrape_config, visibility)` — **full replace, not a patch**: always send the complete corrected config.
- `delete_parser (parser_id*)`
- `test_parser (parser_id | config, url | body, scrape_config)` — dry-run through the production fetch path **without storing anything**. Your main iteration tool; see below.

**Execution:**

- `scrape (parser_id*, url*)` — synchronous single fetch + parse. Data capped at ~48 KB (`"truncated": true` + hint when over; bulk output belongs in a database sink).
- `execute_prebuilt (api*, input*)` — run one prebuilt API synchronously, e.g. `{"api": "instagram-profile", "input": {"username": "..."}}`.
- `create_batch (parser_id + urls | file_path, …, or api + inputs; scrape_config, sink, idempotency_key)` — queued execution with retries. URL sources: inline `urls`, or `file_path` (UTF-8 text one-URL-per-line, or CSV with `file_format`/`url_column`/`csv_has_header`; the path must be on the MCP server's filesystem). **Batches over 100 inputs require a database sink.**
- `get_job (id*)` — poll anything: accepts `j_` (job), `b_` (batch), `wr_` (workflow run) ids.
- `get_status` — credits, running/pending counts, active batch ids. Cheap; call it first.

**Data:**

- `create_database (name*)` — a private hosted SQL database (name: lowercase letters/digits/hyphens).
- `list_databases`
- `query_database (database*, sql*, args)` — run SQL, 1 credit on success. Results are capped (~500 rows); bulk reads go through `POST /v1/databases/{name}/query` or the dump endpoint over HTTP.

**Automation:**

- `manage_cron (op*: create|update|delete|list|get|runs|run_now, …)` — schedule a parser or workflow. Create takes `name`, `description` (required), `schedule` (cron expression) + `timezone`, `target` (`{"parser_id","urls":[…]}` or `{"workflow_id","urls":[…]}`), `sink` (**database sink required** for parser targets; workflow targets must NOT set a cron-level sink — their final stage carries the database sink), `overlap` (`skip` recommended), `enabled`.
- `manage_workflow (op*: create|update|delete|list|get|run|runs, …)` — multi-stage scraping (list page → detail pages). `definition` = 1–4 `stages`, each `{name, description, parser_id, follow, follow_limit, sink, scrape_config}` (+ top-level `dedupe`: `per_run` default | `per_workflow`); `follow` names the parser field whose values become the next stage's URLs.
- `test_workflow (workflow_id*, urls*, max_items_per_stage, test_next_stage)` — synchronous preflight through the production fetch/parse/follow path; creates no runs, batches, or tables. Use before the first real `run`.

## Credits

Cost per fetched URL is set by the parser's `scrape_config` (`useBrowser`,
`proxy`) — this is why picking the right parser type matters (see
**parseium-scraper-tierlist**):

| Fetch mode                          | `proxy: default` | `highquality` / `premium[:cc]` | `hardcore` |
| ----------------------------------- | ---------------- | ------------------------------ | ---------- |
| plain fetch (`useBrowser: false`)   | **1**            | 10                             | 80         |
| browser render (`useBrowser: true`) | **5**            | 25                             | 80         |

- CRUD, listing, and status calls are free. `query_database` = 1 credit on success.
- `test_parser` with `body` = **0 credits** (no fetch) — iterate here. With `url` it
  bills exactly like a scrape and is capped at 30/min.
- Batches reserve credits for all inputs at submit (`402` if short) and settle per job.

## The core loop

1. `get_status` — confirm credits and see what's running.
2. Author a config (choose the type with **parseium-scraper-tierlist**; the four types
   are `html`, `json`, `api`, `regex`).
3. `test_parser` with the inline `config` + a real `url`.
4. Read the diagnostics, fix, repeat. When iterating on selectors/paths, pass the page
   content as `body` instead of `url` — same diagnostics, zero credits, no rate cap
   pressure.
5. `create_parser`, then `scrape` — or scale out below.

Minimal example (html type, list mode):

```json
create_parser {
  "name": "books-list",
  "description": "Title, url and price per book from books.toscrape.com list pages",
  "url": "https://books.toscrape.com/",
  "config": {
    "type": "html",
    "item_selector": "article.product_pod",
    "fields": [
      { "name": "title", "selector": "h3 a", "attr": "title" },
      { "name": "url", "selector": "h3 a", "attr": "href",
        "transform": [{ "op": "resolve_url" }] },
      { "name": "price", "selector": ".price_color", "type": "float",
        "transform": [{ "op": "regex", "pattern": "([0-9.]+)" }] }
    ]
  }
}
```

`test_parser` responses are compact and diagnostic, not a data dump:

```json
{
  "ok": true,
  "fetch": {
    "status": 200,
    "ms": 731,
    "bytes": 51322,
    "mode": "fetch",
    "proxy": "default"
  },
  "items_matched": 20,
  "fields": {
    "title": {
      "matched": 20,
      "nulls": 0,
      "total_bytes": 312,
      "max_value_bytes": 22,
      "sample_bytes": [20, 18],
      "sample": ["A Light in the Attic", "Tipping the Velvet"]
    },
    "price": { "matched": 20, "nulls": 0, "sample": [51.77] }
  },
  "warnings": [],
  "data_sample": {
    "items": [{ "title": "A Light in the Attic", "price": 51.77 }]
  },
  "credits_used": 1
}
```

Byte counts describe complete final values before the displayed samples are
truncated. Treat a large-field warning, or a `max_value_bytes` value approaching
`fetch.bytes`, as a selector-scope failure unless extracting most of the document is
intentional.

`items_matched: null` or all-null fields on a `200` fetch usually means the page renders
client-side — don't jump to browser mode; check the tier-list skill for the embedded-JSON
and backend-API probes first.

## Getting data out: sinks and databases

Every execution has a `sink`: **return** (default — data in the response) or
**database**:

```json
"sink": { "mode": "database", "database": "prices", "table": "books", "key": ["url"] }
```

Tables are created and migrated automatically from your field names/types. Rows
**upsert** by `key` (default: the built-in `_url` column — one row per scraped URL,
re-scrapes update in place). Four meta columns are added for you: `_url`,
`_scraped_at`, `_run_id`, `_job_id`. Verify with `query_database`:

```json
query_database { "database": "prices", "sql": "SELECT title, price, _url FROM books ORDER BY price DESC LIMIT 5" }
```

Required for: batches > 100 inputs, all crons, and (for cron-driven workflows) the final
workflow stage.

## Automation in one paragraph each

**Crons** run a parser over a fixed URL list (or fire a workflow) on a schedule:
`manage_cron {op: "create", name, description, schedule: "0 6 * * *", timezone: "Europe/Berlin", target: {"parser_id": "p_…", "urls": […]}, sink: {…}, overlap: "skip"}`.
`run_now` fires immediately (works even while disabled). A cron that fails 10 scheduled
fires in a row auto-disables — check `op: "runs"` if data stops flowing. Plan limits cap
cron count and minimum interval.

**Workflows** chain parsers: stage 1 scrapes list pages and its `follow` field (e.g.
`detail_url`) feeds stage 2. Create with `manage_workflow`, then **always**
`test_workflow` first — it reports per-stage fetch status, result shape, and follow
diagnostics (candidates found, invalid/duplicate/truncated counts, sample URLs) without
creating anything. Then `manage_workflow {op: "run", urls: […]}` and poll the returned
`wr_` id with `get_job`.

## Rules that bite

- **Updates are full replaces.** Send the complete config every time; there is no merge.
- **Nulls never fail a scrape.** A wrong selector/path yields `null` (or `[]`), not an
  error — watch the dry-run `nulls` counts, and use per-field `"required": true` to make
  a null mark the record as failed.
- `description` is required on `create_parser`/`update_parser` and on cron/workflow
  creates (and each workflow stage).
- Field names become SQL columns: `[a-zA-Z_][a-zA-Z0-9_]{0,47}`, unique, 1–64 fields.
- Use `idempotency_key` on create-shaped calls you might retry.
- Tool results are deliberately compact (≤ ~4 KB diagnostics, ~48 KB scrape cap). If you
  need volume, write to a database sink and query it — don't try to page through tool
  output.
- `404` means "missing **or not yours**" — a wrong id and a foreign id look identical.
- Browser DOM ≠ fetched HTML: what you see in a browser is not what a 1-credit fetch
  sees. The dry-run is the ground truth.
- Leave `proxy` at `default` — the default pool is good; you don't need to choose one.

## Where to go next

- **parseium-scraper-tierlist** — pick the right approach for a target URL (start every
  new target here).
- **parseium-api-parser / parseium-json-parser / parseium-html-parser /
  parseium-regex-parser** — authoring guides per type, with playwright-cli scripts.
- **parseium-browser-scraping** — when JS rendering is genuinely unavoidable.
- **examples/** — end-to-end recipes (e.g. daily competitor price tracking).
