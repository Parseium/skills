# Claude Desktop

Parseium is added to Claude Desktop as a **custom connector** over remote MCP. These steps
are verified against Parseium production; custom connectors are still a beta feature and
the menu labels move between releases.

The user must add the connector and complete browser authentication themselves; tell them
to follow these steps. The agent cannot add the connector or complete OAuth on the user's
behalf.

## Add the connector

For a personal Free, Pro, or Max account:

1. Open **Settings → Connectors**. (The article calls this page **Customize →
   Connectors**; it is the same page. If neither label is visible, have the user search
   settings for "Connectors".)
2. Select **+ Add custom connector**.
3. Enter:
   - **Name:** `Parseium`
   - **URL:** `https://api.parseium.com/mcp`
4. Select **Add**.

Leave **Advanced settings** empty. It exists for servers that require a pre-registered
OAuth client ID and secret; Parseium publishes its protected-resource metadata through
discovery and registers the client dynamically. A client ID entered by hand will not match
a registration Parseium issued and breaks the flow that otherwise works untouched.

There is no field for custom headers, so API-key mode is not available for a Claude Desktop
connector. Use OAuth, which is the recommended path for an interactive client anyway.

Free accounts can hold only one connector at a time.

## Team and Enterprise

An owner adds the connector once for the organization:

1. Open **Organization settings → Connectors**.
2. Select **Add**.
3. Hover **Custom**, then select **Web**.
4. Enter the URL `https://api.parseium.com/mcp`, leaving **Advanced settings** empty.
5. Select **Add**.

Each member then opens **Settings → Connectors**, finds the connector labeled **Custom**,
and selects **Connect** to run their own OAuth flow. Members authenticate individually —
the owner's setup does not authenticate anyone else, and each member's OAuth resolves to
their own Parseium account and credits.

## Authenticate

Select **Connect** beside Parseium. Sign in to Parseium and grant access in the browser
tab that opens. Claude Desktop stores and refreshes the tokens itself; the user never
pastes a token back.

Never ask the user to paste OAuth credentials or an API key into chat.

## Enable in a conversation

Adding and authenticating the connector does not put its tools in a given chat. In the
conversation, use the **+** button at the lower left of the chat box, open **Connectors**,
and toggle Parseium on.

## Verify

Confirm three things separately — a saved connector alone proves none of them:

1. **Settings → Connectors** lists Parseium as connected rather than offering **Connect**.
2. The conversation's **+ → Connectors** menu shows Parseium enabled.
3. Parseium's tools appear in the chat's tool list and a call actually runs.

## Edit or remove

A connector's URL cannot be edited in place. To change it, remove the connector and add it
again: **Settings → Connectors**, then **Remove** or the three-dot menu.

## Troubleshooting

- **Tools missing in a chat:** almost always the per-conversation toggle above, not a
  broken connection. Check **+ → Connectors** before touching the connector itself.
- **Connector fails to add or connect:** confirm the URL is exactly
  `https://api.parseium.com/mcp`, with no trailing slash or path suffix.
- **A local or dev endpoint will never work here.** Anthropic's cloud fetches remote
  connectors, so the URL must be reachable from the public internet — a `localhost` or
  LAN-only address fails regardless of whether the server is running on the user's machine.
- **Re-consent:** remove the connector and add it back to force a clean OAuth flow.
