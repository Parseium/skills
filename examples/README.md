# Parseium use-case examples

Use-case skills are operating recipes that compose Parseium's parser, batch, dataset,
cron, and query primitives into a complete result. They assume **parseium-connect** and
**parseium-getting-started**. Route parser discovery and authoring through
**parseium-scraper-tierlist** and the parser-type skill it selects.

Every example follows the same sequence:

1. **Design** — choose resources, schemas, keys, and scraper tiers.
2. **Build** — create and connect the parsers, databases, and jobs.
3. **Verify** — dry-run extraction and inspect stored rows.
4. **Operate** — schedule, monitor, recover, and control cost.
5. **Consume** — query or export the result the user asked for.

Available now:

- **parseium-price-tracking** — track daily prices and compare today with yesterday.

Candidates for future examples:

- job-postings monitor
- prebuilt social-profile tracker
- news/content watcher
- real-estate listings through `zillow-*` prebuilts
- SEO structured-data auditor
