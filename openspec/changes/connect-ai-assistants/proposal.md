# Proposal: Connect AI Assistants Without Keys

## Why

Trippy is most useful together with an AI assistant, but connecting one is the hardest thing in the app: the wizard creates a key, puts it in a link and asks the user to paste that link somewhere. The key then sits in browser history, server logs and, for assistants that are set up by chat, in the conversation itself.

The hosted MCP server also has to be made safe before every new user is invited to use it:

| Finding | Evidence |
| --- | --- |
| One caller's sign-in is kept for the next | The identity is stored in one object shared by all requests (`trippy_mcp_service.dart:13-19`). A local test on 2026-12-20 showed a request without any key being answered as the previous user |
| The health check shows who that is | `/health` returns the user ID and email address (`trippy_mcp_server.dart:206`) |
| One user's answers can reach others | Messages sent over the older SSE transport go to all open connections (`trippy_mcp_server.dart:262`) |
| Keys travel in web addresses | Ten names for a key in the address are accepted (`trippy_mcp_server.dart:121-130`) |
| The AI model gets keys | Tools let the model receive, create and revoke keys (`trippy_authenticate`, `trippy_generate_pat`, `trippy_revoke_pat`) |
| Keys never end | No expiry and no limit on what a key may do |

## What Changes

**First, on its own: repair the hosted server**
- Every request is handled with its own identity. Nothing is kept from one caller to the next.
- The health check shows no personal data, and answers only go to the connection that asked.
- The three key tools are removed. **BREAKING** for conversations that sign in by giving the model a key.

**Sign-in instead of keys**
- The server supports the standard MCP sign-in (OAuth 2.1). The user gives the assistant only Trippy's public address, or taps a link that fills it in, and then chooses `Allow` on a Trippy page. Trippy creates the access and hands it to the assistant's app directly. The user never sees it, and it is never part of the conversation.
- Access is limited (no deleting of trips, no inviting), ends by itself when unused, and can be ended at any time.
- Access keys remain for tools that cannot sign in. They get an end date and are accepted in a header only. **BREAKING**: keys in web addresses stop working after a transition period.

**A guided first start**
- New users choose between planning a trip with their AI, a short tour by hand, or neither.
- The AI flow has three steps: connect, watch the assistant plan a test trip, ask for a change and see it.
- Each assistant gets the shortest way it supports: a link, one address to paste, or one message to paste.
- A public guide written for assistants lets them connect themselves and help the user.

**Out of scope**
- An assistant built into Trippy, and changes to what the itinerary tools do.
- Being listed in the assistants' own directories is prepared here, but the decision is theirs.

## Capabilities

### Modified Capabilities
- `mcp-integration`: Sign-in, separation of callers, limits and end of access, keys, and the public guide.
- `onboarding-and-settings`: The first start, the assistant flow, and connected assistants in Settings.

## Impact

- **MCP server**: New sign-in endpoints; three tools removed; the others keep their names and fields.
- **Firestore and rules**: New collections for connections, registered apps and short-lived codes. Users may read and end their own connections; everything else is for the server only. Trip data does not change.
- **Web**: New pages `/connect` and `/allow`, and the public guide `/agents.md` with `/llms.txt`.
- **Web and Android app**: Uses the screens drawn in `ux-overhaul`. The server part does not wait for the redesign.
- **Offline caching and JSON export**: Not affected. Connecting needs a connection.
- **Order**: Task group 1 should be released at once. Groups 2 to 4 come before the flow in the app.
