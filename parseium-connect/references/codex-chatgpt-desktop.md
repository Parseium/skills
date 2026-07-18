# Codex/ChatGPT desktop app

This recipe is verified for the Codex/ChatGPT desktop app. The user must perform the
desktop-app setup and browser authentication themselves; tell them to follow these
steps. The agent cannot add the server or complete OAuth on the user's behalf.

In the ChatGPT/Codex desktop app:

1. Open **Settings → MCP servers**.
2. Select **Add server**.
3. Enter:
   - **Name:** `parseium`
   - **Transport:** **Streamable HTTP**
   - **URL:** `https://api.parseium.com/mcp`
4. Select **Save** and then **Restart**.
5. Return to **Settings → MCP servers** and select **Authenticate** beside Parseium.
6. Complete the browser OAuth flow.
7. Start a new task and enter `/mcp` to confirm that Parseium's tools are available.

Do not ask the user to paste OAuth credentials or an API key into chat. If the tools are
not visible after authentication, have the user confirm that the app was restarted and
that `/mcp` was entered in a new task.
