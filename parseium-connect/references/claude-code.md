# Claude Code

Use browser OAuth for a person's local Claude Code CLI. These steps are verified with
Claude Code `2.1.211` and Parseium production.

Adding the server and authenticating are two separate steps. `claude mcp add` only writes
config; the OAuth flow runs later from inside a session. Do not report success after the
add command alone.

## Inspect before changing

```bash
claude --version
claude mcp get parseium
```

If the server does not exist, `claude mcp get` reports that; continue with a fresh
install. If it exists and reports `Type: http` with the exact production URL, keep it and
go to **Authenticate**. Otherwise remove only that broken entry before recreating it:

```bash
claude mcp remove parseium
```

`claude mcp remove` deletes from whichever scope holds the entry. Pass `-s <scope>` only
when the same name exists in more than one.

## Add over HTTP

```bash
claude mcp add --transport http parseium https://api.parseium.com/mcp
```

`parseium` is a local label. Every later command, and the entry the user picks in `/mcp`,
must use the same name.

`--transport http` is required, and the name comes before the URL. Without the flag,
Claude Code prints a warning but still saves a **stdio** server whose command is literally
the URL, which then reports:

```text
Status: ✘ Failed to connect
Type: stdio
Command: https://api.parseium.com/mcp
```

Remove that entry and re-add it with `--transport http`.

Do not pass `--client-id`, `--callback-port`, or an OAuth resource override. Parseium
publishes its protected-resource metadata through discovery and registers the client
dynamically. Those flags exist for servers needing pre-registered redirect URIs.

Do not pass `--header "Authorization: Bearer <key>"` with a real key here — the literal
value lands in the config file, and a rejected header makes Claude Code report the
connection as failed rather than falling back to OAuth. See **API-key mode** below.

### Scope

Scope defaults to `local`: private to the user, in the current project only, stored in
`~/.claude.json`. For a connection available in every project on the machine:

```bash
claude mcp add --transport http parseium https://api.parseium.com/mcp --scope user
```

Use `--scope project` only if the user wants the entry written to `.mcp.json` and shared
with everyone who checks out the repo; project servers additionally require an in-session
approval prompt before they connect.

## Authenticate

Start a Claude Code session — or restart the one that was already open when the server
was added — and run:

```text
/mcp
```

Select **parseium**, start the authentication flow, then sign in to Parseium and click
**Allow** in the browser tab that opens. Claude Code stores and refreshes the tokens
itself; the user never pastes a token back.

If the browser does not open by itself, have the user open the printed URL manually. If
the post-consent redirect fails with a connection error, have them paste the full callback
URL from the browser's address bar into the prompt Claude Code shows.

Equivalent flow without opening a session (Claude Code ≥ 2.1.186):

```bash
claude mcp login parseium
```

On SSH or a Linux box with no display server, the command detects the missing browser and
prints the authorization URL instead; the user opens it locally and pastes the redirect URL
back, so the terminal must be interactive (`ssh -t`). Force that prompt with `--no-browser`
(≥ 2.1.191):

```bash
claude mcp login parseium --no-browser
```

Non-interactive runs (`claude -p`, Agent SDK) have no `/mcp` panel and cannot run OAuth.
Sign in first from an interactive session or with `claude mcp login`.

## Reconnect

Claude Code flags a server as needing authentication when Parseium answers `401` or `403`,
and shows a startup notice naming it. It refreshes expired tokens automatically and only
flags the server if the refresh itself fails. When it does, open `/mcp`, select parseium,
and choose **Re-authenticate**.

To force clean re-consent, clear the stored credentials first — `claude mcp logout
parseium`, or **Clear authentication** in the `/mcp` menu — then authenticate again.

## Verify

```bash
claude mcp get parseium
claude mcp list
```

Both health-check the server. A working entry reports:

```text
Status: ✔ Connected
Type: http
URL: https://api.parseium.com/mcp
```

An entry that reports needing authentication has valid config but no completed OAuth; go
back to **Authenticate**. `✘ Failed to connect` with `Type: stdio` is the missing
`--transport http` above.

`✔ Connected` proves transport and authentication. It does not prove tools loaded into a
session that was already open when the server was added — restart Claude Code, run `/mcp`,
and confirm parseium is connected with its tools visible. The `/mcp` panel shows a tool
count per server and flags a server that advertises tools but exposes none.

## API-key mode for automation

Only for unattended use. Keep the key out of the config file: put a literal `${VAR}`
reference in the header and let Claude Code expand it at load time from the environment.
Expansion works in `.mcp.json` — project scope — for `url` and `headers`.

Single-quote the header so the shell does not expand the variable before Claude Code
stores it:

```bash
claude mcp add --transport http parseium https://api.parseium.com/mcp \
  --scope project \
  --header 'Authorization: Bearer ${PARSEIUM_API_KEY}'
```

Supply `PARSEIUM_API_KEY` from the CI secret store or the user's own shell — never from a
value typed into chat. An unset variable with no `${VAR:-default}` fallback leaves the
literal `${PARSEIUM_API_KEY}` text in the header and Claude Code warns about the missing
variable; the server then fails auth rather than falling back to OAuth.

Do not combine header auth with interactive OAuth on one entry unless there is a
deliberate fallback requirement.
