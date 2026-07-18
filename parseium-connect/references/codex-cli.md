# Codex CLI

Use browser OAuth for a person's local Codex CLI. These steps are verified with
`codex-cli 0.144.5` and Parseium production.

## Inspect before changing

```bash
codex --version
codex mcp get parseium
```

If the server does not exist, `codex mcp get` may fail; continue with a fresh install.
If it exists and reports `transport: streamable_http` with the exact production URL,
keep it and try the login command under **Reconnect**. Otherwise, remove only that
broken entry before recreating it:

```bash
codex mcp remove parseium
```

## Add with OAuth

Run:

```bash
codex mcp add parseium --url https://api.parseium.com/mcp
```

Codex should detect OAuth, print an authorization URL, and wait on a loopback callback.
Keep the command running while the user opens the URL, signs in to Parseium, and grants
access in their browser.

Do **not** pass `--oauth-resource`. Parseium already publishes the resource through
discovery. Codex 0.144.5 can append both the discovered and configured values, causing
Clerk to reject the authorization request because `resource` appears twice.

Do not write `url` without the leading `--`; Codex then saves an stdio server whose
command is literally `url`, and OAuth login fails with:

```text
OAuth login is only supported for streamable HTTP servers.
```

## Reconnect

If the HTTP entry is correct but authentication is missing or expired, run:

```bash
codex mcp login parseium --scopes openid
```

If the resulting authorization URL contains `resource=` twice, remove and recreate the
entry with only `--url`; an `oauth_resource` override is still saved in the config.

## Verify

```bash
codex mcp get parseium
codex mcp list
```

The entry must report:

```text
transport: streamable_http
url: https://api.parseium.com/mcp
```

Start a new Codex session if one was already open when the server was added, then use
`/mcp` to confirm that Parseium is connected and its tools are visible.

## Interpret OAuth output

- `OAuth provider rejected discovered scopes. Retrying without scopes...` is an
  automatic compatibility retry, not the final failure. Judge the flow by what follows.
- A browser URL with one `resource=https://api.parseium.com/mcp` is expected.
- A loopback `http://127.0.0.1:<port>/callback/...` redirect is normal for a local CLI.
  The CLI process must remain alive and the browser must be able to reach that machine.

## API-key mode for automation

For non-interactive use, expose the key to the Codex process without putting its value
in `config.toml`. In an interactive Bash session, read it without echoing or recording
the value in shell history:

```bash
read -rsp 'Parseium API key: ' PARSEIUM_API_KEY
export PARSEIUM_API_KEY
printf '\n'
codex mcp add parseium \
  --url https://api.parseium.com/mcp \
  --bearer-token-env-var PARSEIUM_API_KEY
```

Prefer a CI secret store over a persistent shell export. Do not combine bearer-token
mode with interactive OAuth unless there is a deliberate fallback requirement.
