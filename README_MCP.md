# Trippy Model Context Protocol (MCP) Server

The **Trippy MCP Server** enables conversational AI models (Claude, ChatGPT, Gemini, Antigravity, Cursor, and mobile/web clients) to interact directly with your Trippy travel itineraries, stays, flights, and activities.

---

## Key Capabilities

1. **AI Daily Itinerary Translation (`trippy_apply_suggested_itinerary`)**:
   - Ask an LLM to propose a complete daily itinerary for any day or destination.
   - Once approved, the LLM translates the plan directly into Trippy activities, lodgings, and flights for that day.
2. **Read & Write Operations**:
   - List trips, inspect day-by-day schedules, view flights and stays.
   - Create, update, or remove activities, stays, flights, and day locations.
3. **Modification Source & Last-Modified Tracking**:
   - All objects created or edited via MCP are automatically stamped with `lastModifiedSource: "mcp"` and `lastModifiedAt: <timestamp>`.
   - Trippy UI displays a distinct purple robot badge (`MCP Server • <time>`) on all cards and detail sheets when modified via MCP, or a slate badge (`Trippy UI • <time>`) when modified in the app.
4. **Sign-in without keys**:
   - On the hosted server, assistants sign in with OAuth: the user sees Trippy's **Allow** page once. `lib/mcp/trippy_sign_in.dart` has the server's part, `lib/views/onboarding/allow_screen.dart` the page.
   - Tools that cannot sign in use an access key from Trippy (Settings, Assistants, Access keys) in the `Authorization: Bearer` header. Keys end after 90 days.
   - On your own computer without a key, the server offers a sandbox with a sample trip (`sample_trip.json`).

---

## Running the Server

### 1. Standard I/O (Claude Desktop, Antigravity IDE, Cursor)
```bash
dart run bin/trippy_mcp_server.dart
```

### 2. HTTP & Server-Sent Events (ChatGPT Actions, Gemini, Web & Mobile)
```bash
dart run bin/trippy_mcp_server.dart --port 8080
```
- **MCP JSON-RPC Endpoint**: `POST http://localhost:8080/mcp`
- **SSE Stream Endpoint**: `GET http://localhost:8080/sse`
- **Health Check**: `GET http://localhost:8080/health`

---

## Client Configuration

### Claude Desktop
Add to your `claude_desktop_config.json`:
```json
{
  "mcpServers": {
    "trippy": {
      "command": "dart",
      "args": ["run", "bin/trippy_mcp_server.dart"],
      "cwd": "/path/to/Trippy",
      "env": {
        "TRIPPY_PROJECT_ID": "trippy-prod-4524f"
      }
    }
  }
}
```

### Antigravity IDE & Cursor
Use the included `mcp_config.json`:
```json
{
  "mcpServers": {
    "trippy": {
      "command": "dart",
      "args": ["run", "bin/trippy_mcp_server.dart"],
      "env": {
        "TRIPPY_PROJECT_ID": "trippy-prod-4524f"
      }
    }
  }
}
```

### Remote Cloud Run Endpoints
- **Streamable HTTP POST**: `https://trippy-mcp-server-392329008088.us-central1.run.app/mcp`
- **Server-Sent Events (SSE)**: `https://trippy-mcp-server-392329008088.us-central1.run.app/sse`
- **Health Check**: `https://trippy-mcp-server-392329008088.us-central1.run.app/health`

### Hosted assistants (Claude, ChatGPT, Gemini, Grok, Muse, Cursor, VS Code)
Add a custom remote MCP server with the address `https://trippy-mcp-server-392329008088.us-central1.run.app/mcp` and no key. The assistant opens Trippy's Allow page. The app shows the steps for each assistant under Settings, Assistants, and assistants can read `https://trippy-prod-4524f.web.app/agents.md`.

Keys in the address (`?key=`) end up in histories and logs. They stop working on 2027-03-01.

---

## Exposed MCP Tools

| Tool Name | Description |
|---|---|
| `trippy_apply_suggested_itinerary` | **Main Use Case**: Direct translation of an approved daily itinerary into Trippy activities, stays, and flights with `lastModifiedSource: "mcp"`. |
| `trippy_list_trips` | Lists all trips with destinations, dates, and item counts. |
| `trippy_get_trip_details` | Returns full details (itinerary, stays, flights, locations) for a trip. |
| `trippy_create_trip` | Creates a new trip. |
| `trippy_update_trip` | Updates trip details and metadata. |
| `trippy_set_day_locations` | Updates the city/neighborhood locations planned for a specific date. |
| `trippy_create_activity` | Adds a scheduled activity with ticketUrl, links, and attachments. |
| `trippy_update_activity` | Updates an activity (supports notes, cost, ticketUrl, links/addLinks, attachments/addAttachments). |
| `trippy_delete_activity` | Deletes an activity from a trip. |
| `trippy_create_stay` | Adds a hotel, rental, or overnight flight stay with links and attachments. |
| `trippy_update_stay` | Updates a stay (supports dates, times, notes, address, links/addLinks, attachments/addAttachments). |
| `trippy_delete_stay` | Deletes a stay. |
| `trippy_create_flight` | Adds a flight booking with links and attachments. |
| `trippy_update_flight` | Updates a flight booking (supports seats, gates, terminals, notes, links/addLinks, attachments/addAttachments). |
| `trippy_delete_flight` | Deletes a flight booking. |
| `trippy_add_link` | Adds a reference link or attachment URL to any stay, activity, flight, or the trip itself. Supports all web URLs (including Expedia, Booking, Airbnb, or session-protected links) without external validation. |
| `trippy_upload_attachment` | Adds a file (QR code, PDF, picture) to a flight, stay, activity or trip: from a public `fileUrl`, as base64 `data` for small files, or as a `file` passed by ChatGPT. Under 25 MB. |
| `trippy_create_upload_link` | Returns a one-time link and a `curl` command to upload a file from disk. Works for 15 minutes. The best way for assistants that can run commands. |

---

## Hosting on Google Cloud Run

To host the Trippy MCP Server on Google Cloud Run with streamable HTTP and SSE transport per the [Google Cloud MCP Server Hosting Guide](https://docs.cloud.google.com/run/docs/host-mcp-servers):

```bash
# 1. Select the Firebase/GCP project
gcloud config set project trippy-prod-4524f

# 2. Deploy directly using the included Dockerfile
gcloud run deploy trippy-mcp-server \
  --source . \
  --region us-central1 \
  --port 8080

# 3. Connect local AI clients securely via Cloud Run proxy
gcloud run services proxy trippy-mcp-server --region us-central1 --port=8080
```

