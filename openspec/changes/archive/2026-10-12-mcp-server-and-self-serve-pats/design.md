# Design: Trippy MCP Server, Modification Provenance, Self-Serve PATs, and Trip-Level Notes (Iterations #22–#24)

## Context

Connected external AI assistants directly to live Cloud Firestore trips via an official Dart MCP server hosted on Cloud Run, secured with user-owned Personal Access Tokens and clear UI provenance indicators (see `proposal.md`).

## Goals / Non-Goals

**Goals:**
- Support local IDEs (stdio) and remote web/mobile AI clients (Streamable HTTP POST + SSE) from a single Dart server sharing Trippy's domain models.
- Never store raw Personal Access Tokens in Firestore; authenticate using SHA-256 hashes bound to the owning Firebase UID.
- Prevent duplicate itinerary entries when AI assistants iteratively refine a day's schedule.

**Non-Goals:**
- OAuth 2.1 Dynamic Client Registration flow (PAT query/header authentication covers Grok, Gemini, ChatGPT, and mobile MCP clients cleanly).

## Decisions

- **Firestore-Backed Self-Serve PATs (`/mcp_api_keys/{keyHash}`)**: Generates 192-bit `Random.secure()` tokens prefixed with `trippy_pat_`, stores only SHA-256 hash + UID + description + prefix in Firestore, and validates dynamically in real time without Cloud Run redeployments.
- **Multi-Layer Security Gates**: Public HTTP endpoints require a valid PAT, pre-shared key, or cryptographically verified Firebase ID token; unverified email logins are rejected, and unauthenticated sessions are isolated in an in-memory `sample_trip.json` sandbox.
- **Smart In-Place Merge in `trippy_apply_suggested_itinerary`**: Matches existing items by ID, normalized title, substring containment, or time+location overlap, merging notes/links/attachments cleanly instead of creating duplicates.
- **Minimal Visual Noise for Provenance**: Icon-only purple robot badge signals MCP edits; absence of badge implies normal user UI edits.
- **Decoupled Hourly Grid Lines**: Positioned 1px grid lines at exact `h * hourHeight` offsets independently from time labels so on-the-hour activities align pixel-accurately.

## Risks / Trade-offs

- [Minimum 48dp height for <=15-min activities still caused visual overlap when adjacent to immediately following activities] → Refined in Iteration #26 to 30-min minimum card size with dynamic overlap lane splitting.
