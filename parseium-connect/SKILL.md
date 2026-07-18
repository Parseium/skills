---
name: parseium-connect
description: Connect and troubleshoot the hosted Parseium MCP server in agent clients. Use for first-time setup, OAuth login, connection verification, transport errors, or authentication failures. Currently contains verified Codex CLI, Codex/ChatGPT desktop, Claude Code, and Claude Desktop flows and is the shared home for future client recipes.
---

# Connect Parseium

Connect clients to the production Streamable HTTP endpoint:

```text
https://api.parseium.com/mcp
```

Prefer browser OAuth for interactive clients. Use an API key only for unattended
automation or a client without OAuth support. Never ask a user to paste an API key into
chat, place one directly in a command, or print stored OAuth credentials.

## Choose the client

Read only the matching reference before giving commands or changing configuration:

- **Codex CLI:** read [references/codex-cli.md](references/codex-cli.md).
- **Codex/ChatGPT desktop app:** read [references/codex-chatgpt-desktop.md](references/codex-chatgpt-desktop.md).
- **Claude Code:** read [references/claude-code.md](references/claude-code.md).
- **Claude Desktop:** read [references/claude-desktop.md](references/claude-desktop.md).
- **Any other client:** no verified recipe is bundled yet. Say so instead of adapting
  another client's flags from memory. Add each verified recipe as a direct file under
  `references/` and list it here.

Keep shared policy in this file and client-specific commands, verification, and known
version quirks in the client reference. Do not create a separate skill per client.

## Shared workflow

1. Identify the exact client and whether the session is local, remote, or unattended.
2. Inspect an existing entry before replacing it. Do not remove a working connection.
3. Configure the endpoint as **Streamable HTTP**, never as a local stdio command.
4. Let the client discover Parseium's OAuth protected-resource metadata. Do not add a
   resource override unless the client reference explicitly requires one.
5. Have the user complete sign-in and consent in their own browser. Never attempt to
   handle their credentials or authorization grant.
6. Verify transport, endpoint, authentication, and tool visibility separately. A saved
   entry alone does not prove OAuth completed or tools loaded into an existing session.
7. When troubleshooting, report the failing layer and preserve the exact final error.

## Authentication facts

- Parseium's OAuth scope is `openid`.
- The server advertises OAuth from its unauthenticated `401` challenge and protected-
  resource metadata; capable clients should discover the authorization server.
- OAuth and API keys resolve to the same Parseium account, credits, limits, and owned
  resources.
- API-key fallback supports `Authorization: Bearer <key>` and `X-API-Key: <key>`, but
  configure keys through environment variables or the client's secret store.
