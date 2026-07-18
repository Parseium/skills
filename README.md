# Parseium agent skills

Installable skills that teach an agent how to connect to and use the Parseium MCP server
— a hosted scrape → parse → store runtime. Each folder is one self-contained skill in
the standard `SKILL.md` (+ optional resources) format; install it using the target
agent's skill mechanism.

## Start here

| Skill                               | Use it when                                                                                           | Status       |
| ----------------------------------- | ----------------------------------------------------------------------------------------------------- | ------------ |
| `parseium-connect/`                 | Connect or troubleshoot an MCP client (Codex CLI, Codex/ChatGPT desktop, Claude Code, Claude Desktop) | ✅ available |
| `parseium-getting-started/`         | After connection: learn the tools, credits, and the create → test → scrape loop                       | ✅ available |
| `parseium-scraper-tierlist/`        | You have a target URL and must pick an approach (tier list S+ → F + page recon scripts)               | ✅ available |
| `parseium-api-parser/`              | S tier — the site's backend API returns JSON                                                          | ✅ available |
| `parseium-json-parser/`             | A tier — JSON embedded in the HTML (`__NEXT_DATA__`, ld+json)                                         | ✅ available |
| `parseium-html-parser/`             | B tier — server-rendered HTML, CSS/XPath selectors                                                    | ✅ available |
| `parseium-regex-parser/`            | C tier — regex over raw bodies                                                                        | ✅ available |
| `parseium-browser-scraping/`        | D/F tier — JS rendering genuinely required                                                            | ✅ available |
| `examples/parseium-price-tracking/` | Recipe: daily competitor price tracking into a SQL table                                              | ✅ available |

The rule of thumb the whole collection encodes: **prefer the cheapest, fastest tier that
provably has the data** — prebuilt API > site's backend API (`api`) > embedded JSON
(`json`) > static HTML (`html`) > regex > browser rendering. Speed and credits both fall
off a cliff once a real browser is involved. (Proxy quality is not a knob you need to
turn — the `default` proxy pool is good; leave it alone.)

The recon and authoring skills drive a headless browser through **playwright-cli**. If
it's missing on the machine:

```sh
npm install -g @playwright/cli@latest
playwright-cli --help   # verify
```

Build plan and task specs: `docs/skills-plan/` in this repo (all eight tasks landed).
