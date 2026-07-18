---
name: parseium-scraper-tierlist
description: Pick the right Parseium scraping approach for a target URL before authoring anything — the tier list (prebuilt API > backend API > embedded JSON > static HTML > regex > browser) plus a playwright-cli recon ladder that classifies a page in ≤5 CLI calls. Use when you have a URL and must choose a parser type; hands off to the matching authoring skill.
---

# Choosing the scraper type (the tier list)

Every Parseium target gets classified **before** you author a parser. Two axes decide
everything:

- **Rendering mode** drives cost and speed: a plain fetch is 1 credit and sub-second; a
  browser render is 5 credits and takes seconds. (Higher proxy tiers exist and multiply
  cost, but leave `proxy` at its default — the default pool is good; you don't need to
  pick one.)
- **Extraction source** drives stability: JSON field names survive redesigns; CSS
  selectors don't.

So: prefer JSON over HTML, and prefer no browser over browser. The recon ladder below
proves which tier a page belongs to in ≤5 CLI calls — never guess, and never assume a
page needs a browser because it "looks dynamic".

## Prerequisite: playwright-cli

Recon uses the playwright-cli headless browser. If it's not installed:

```sh
npm install -g @playwright/cli@latest
playwright-cli --help   # verify
```

Run all recon commands (and these scripts) **from one working directory** — session
state lives in `./.playwright-cli/` of the cwd, so switching directories mid-recon
loses the browser. `--session NAME` isolates parallel recons in that same cwd.

## The tier list

| Tier | Approach                                             | Parser type / config                | Credits/URL            | Why it ranks here                                                        |
| ---- | ---------------------------------------------------- | ----------------------------------- | ---------------------- | ------------------------------------------------------------------------ |
| S+   | Prebuilt API exists for the target                   | none — `execute_prebuilt`/api batch | per catalog (mostly 1) | zero authoring, maintained by Parseium; always check first               |
| S    | Site's own backend API returns JSON                  | `api`                               | 1                      | fastest, smallest payloads, field names stable across redesigns          |
| A    | JSON blob embedded in the HTML (`__NEXT_DATA__` etc) | `json`                              | 1                      | full server state; gjson paths beat CSS selectors for stability          |
| B    | Server-rendered HTML, CSS/XPath                      | `html`                              | 1                      | works wherever content is in the raw HTML; selectors break on redesigns  |
| C    | Regex over the raw body                              | `regex`                             | 1                      | non-HTML/non-JSON bodies or one stubborn value; most brittle             |
| D    | Browser render → structured extraction               | `json`/`html` + `useBrowser: true`  | 5                      | 5× cost, slow; only when the raw fetch **provably** lacks the data       |
| F    | Browser render → CSS selectors                       | `html` + `useBrowser: true`         | 5                      | same cost as D but strictly more brittle — the sign you gave up too soon |

Follow-up skill per tier: S+ → **parseium-getting-started** (`execute_prebuilt`), S →
**parseium-api-parser**, A → **parseium-json-parser**, B → **parseium-html-parser**,
C → **parseium-regex-parser**, D/F → **parseium-browser-scraping**.

## Step 0 — prebuilt check (S+)

If the target is one of these platforms, stop — no parser, no recon. Use
`execute_prebuilt` (or an `api` + `inputs` batch):

`instagram-profile` `instagram-post` `instagram-posts` `instagram-reels` ·
`tiktok-profile` `tiktok-video` `tiktok-comments` · `youtube-channel` `youtube-video`
`youtube-transcript` `youtube-comments` `youtube-channel-videos`
`youtube-channel-shorts` `youtube-search` · `reddit-post` `reddit-user` ·
`linkedin-profile` `linkedin-company` `linkedin-post` · `zillow-search`
`zillow-details` · `indeed-job` · `app-store` `app-store-search`

## The recon ladder

Work top-down; stop at the first rung that holds. Each script prints compact JSON —
none ever dumps a page into your context.

### 1. Network probe (S — `api` parser)

```sh
scripts/list-json-requests.sh [--session NAME] <url>
# → [{url, method, status, bytes}]  sorted by size desc, max 20
```

Opens the page and captures every JSON (XHR/fetch) response. The biggest rows are the
data payload candidates — the page's own backend API. Then **prove the endpoint works
standalone**, without browser headers:

```sh
curl -s "<candidate-url>" | head -c 400
```

Valid JSON back from plain curl → **S tier**: author an `api` parser against the
endpoint URL (see **parseium-api-parser**, including what to do when the endpoint wants
specific headers/params). Empty list or only trivial payloads → descend.

### 2. Embedded-JSON probe (A — `json` parser)

```sh
scripts/find-json-blobs.sh [--session NAME] [<url>]
# → [{selector_hint, id, type, var, kind, bytes, top_keys, in_raw_fetch}]
```

Scans `<script>` tags for JSON blobs > 1 KB (`__NEXT_DATA__`, `application/ld+json`,
`window.__STATE__ = {…}` / `var data = […]` assignments) — and, critically, greps a
plain fetch of the same URL for each blob: **`in_raw_fetch: true` is what makes it A
tier.** Use `selector_hint` as the `json_source` selector (`kind: "json"`) or build a
`json_source` pattern around `var`/the assignment (`kind: "window_assign"`); `top_keys`
is where your gjson paths start (see **parseium-json-parser**). `in_raw_fetch: false`
means the blob only exists after JS runs — note it and jump to rung 5, it's the best D
option.

### 3. Raw-HTML probe (B — `html` parser)

Pick the repeating-item selector from the rendered page (one `eval`, or the snapshot
from `open`), then:

```sh
scripts/compare-raw-vs-dom.sh [--session NAME] <url> '<css-selector>'
# → {dom_count, raw_count, raw_status, raw_bytes, verdict}
```

`raw_count ≈ dom_count` → **B tier**: the content is server-rendered; author an `html`
parser (see **parseium-html-parser**). `raw_count: 0` with a healthy `dom_count` → the
page is client-rendered; descend. A partial count usually means lazy-loading — B tier
may still cover what you need; verify with a `test_parser` url-mode dry-run.

### 4. Regex fallback (C — `regex` parser)

No structured hold, but the value is textually present in the raw body (check with
`curl -s <url> | grep -o '<something near the value>' | head`)? Non-HTML bodies (plain
text, CSV-ish, XML you won't parse properly, inline JS)? → **C tier**, see
**parseium-regex-parser**. Reserve it for bodies that genuinely aren't HTML/JSON or for
one stubborn value alongside another parser.

### 5. Browser mode (D/F — last resort)

Only when rungs 1–4 all **provably** failed. Browser mode changes _fetching_, not
_extraction_ — so re-run the probes against the **rendered** page before writing any
config: rung 2's blob (with `in_raw_fetch: false`) or a post-render API capture beats
selector scraping on the rendered DOM. Browser + embedded JSON (D) survives redesigns;
browser + selectors (F) is the most brittle and expensive thing you can author. Hand
off to **parseium-browser-scraping**.

A blocked fetch (403/429/challenge page on rung 3's raw fetch) is **not** a rendering
problem — don't conclude D/F from it. Blocked-site handling also lives in
**parseium-browser-scraping**. Don't touch `proxy` for it: the default pool is good.

## Caveat — the browser is recon, not ground truth

playwright-cli shows the JS-rendered DOM; a 1-credit production fetch gets raw HTML
with no JS. Selectors that work in the browser can return `null` in production: lazy
images (`data-src` raw vs `src` rendered), JS-injected attributes, client-rendered
content, hydration rewrites. The ladder's raw-vs-rendered comparisons exist to catch
this early, but the final word is always Parseium's own fetch path:

- `test_parser` with `body` — **0 credits**, no fetch: iterate selectors/paths freely.
- `test_parser` with `url` — billed like a scrape (30/min cap): the production-path
  ground truth. Run it once before `create_parser`.

If a url-mode dry-run returns all-null fields on HTTP 200, the page renders
client-side — go back to rung 2, don't reach for `useBrowser`.

## Output of this skill

A one-line decision, e.g.: "Rung 1 held: `/api/search?q=…` returns the full result set
via plain curl → S tier, `api` parser — continuing with parseium-api-parser." Then load
that skill and author there.
