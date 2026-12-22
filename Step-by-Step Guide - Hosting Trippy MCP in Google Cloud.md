# Step-by-Step Guide: Hosting Trippy MCP in Google Cloud

> **Reference**: [Google Cloud Run Documentation: Host MCP servers on Cloud Run](https://docs.cloud.google.com/run/docs/host-mcp-servers)  
> **Target Project**: `trippy-prod-4524f` (Firebase & Google Cloud Platform)  
> **Server Image / Binary**: Built from [bin/trippy_mcp_server.dart](bin/trippy_mcp_server.dart) via [Dockerfile](Dockerfile)

---

## Architecture Overview

The **Trippy MCP Server** standardizes how AI agents (Claude, Antigravity IDE, ChatGPT Actions, Gemini, mobile/web clients) interact with your travel planner data.

```
┌─────────────────────────────────┐
│ AI Clients                      │
│ • Claude Desktop                │
│ • Antigravity IDE / Cursor      │
│ • ChatGPT Custom Actions        │
│ • Gemini Web & Mobile Apps      │
└───────────────┬─────────────────┘
                │
                │ Streamable HTTP (POST /mcp) or SSE (GET /sse)
                ▼
┌────────────────────────────────────────────────────────┐
│ Google Cloud Run (`trippy-mcp-server`)                 │
│                                                        │
│ • Port 8080 (auto-injected $PORT)                      │
│ • High-performance native compiled Dart binary         │
│ • MCP tools for trips                                  │
│ • Itinerary translation engine                         │
│ • Sign-in for assistants, access keys for other tools   │
└────────────────────────────────────────────────────────┘
```

- **Transport Types Supported**:
  - **Server-Sent Events (SSE)**: `GET /sse` (events) + `POST /messages` (incoming JSON-RPC).
  - **Streamable HTTP POST**: `POST /mcp` (standard JSON-RPC 2.0).
  - **Health & Info**: `GET /health` or `GET /`.
- **Cloud Run Advantage**: Automatic HTTPS, response streaming, scaling down to zero when idle, and managed Google IAM authentication.

---

## Step 1: Prepare Google Cloud & Enable Services

Make sure you have the [Google Cloud SDK (`gcloud`)](https://cloud.google.com/sdk/docs/install) installed, authenticated, and configured to your project:

```bash
# 1. Sign in to your Google Cloud account
gcloud auth login

# 2. Set the active project to Trippy
gcloud config set project trippy-prod-4524f

# 3. Enable Cloud Run, Cloud Build, and Artifact Registry APIs
gcloud services enable run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com
```

---

## Step 2: Containerization ([Dockerfile](Dockerfile) & [.dockerignore](.dockerignore))

The repository includes a multi-stage [Dockerfile](Dockerfile) and [.dockerignore](.dockerignore) optimized for Cloud Run:

- **Stage 1 (Builder)**: Uses Google's official `dart:stable` image to download pure-Dart packages (`uuid`) and compiles [bin/trippy_mcp_server.dart](bin/trippy_mcp_server.dart) into a standalone native Linux executable using `dart compile exe`.
- **Stage 2 (Runtime)**: Copies only the compiled binary and `sample_trip.json` into a clean, minimal `debian:bookworm-slim` image (~30 MB) with SSL CA certificates installed.
- **Port Contract**: Listens on `0.0.0.0` on the port assigned by Cloud Run's `$PORT` environment variable (default `8080`).

---

## Step 3: Deploy to Cloud Run

Use the command in [deployment commands.md](deployment%20commands.md). The service is public, because assistants connect from their own servers, but without access it answers only with status 401 and where to sign in.

`TRIPPY_PUBLIC_URL` is the address of the service. The sign-in uses it, so change it together with the address in the app (`McpTokenService.serverUrl`). `TRIPPY_WEB_URL` is the web app that shows the Allow page.

- **Assistants** sign in with OAuth. The user chooses **Allow** in Trippy, and can end it in Settings at any time. Each assistant gets access to exactly one account.
- **Tools that cannot sign in** send an access key from Trippy's Settings in the `Authorization: Bearer` header. Trippy keeps only a hash of it, and it ends after 90 days.
- **Keys in the address** (`?key=`) are refused from 2027-03-01, because addresses end up in histories and logs.

---

## Step 4: Check It

```bash
curl https://<YOUR-CLOUD-RUN-URL>/health
curl -i -X POST https://<YOUR-CLOUD-RUN-URL>/mcp -d '{}'
curl https://<YOUR-CLOUD-RUN-URL>/.well-known/oauth-protected-resource/mcp
```

The first answers `"status": "online"`, the second status 401 with a `WWW-Authenticate` header, and the third names the service and its sign-in server.

---

## Quick Reference Summary

| Task | Command |
|---|---|
| **View Service Logs** | `gcloud run services logs tail trippy-mcp-server --region us-central1` |
| **Update Service Config** | `gcloud run services update trippy-mcp-server --region us-central1` |
