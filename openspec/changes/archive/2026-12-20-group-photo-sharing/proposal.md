# Proposal: External Photo Sharing Hub and Native Share-to-Trippy Integration

## Why

Travelers—especially groups of friends—already edit and store vacation photos in dedicated platforms like Adobe Lightroom, Google Photos, Microsoft OneDrive, Google Drive, or Amazon Photos. Rebuilding photo hosting infrastructure inside Trippy would duplicate storage costs and bloat offline caches, yet switching between scattered album links across a group makes it hard to collect and relive everyone's trip photos together.

## What Changes

- **Zero Custom Photo Hosting — Group Photo Hub**: Introduce a Trip & Group Trip Photo Hub that designates a **Primary Shared Album** plus any number of **Participant Albums** from different parties, without hosting raw vacation photo libraries in Firebase Storage.
- **Pluggable Multi-Provider Architecture (`PhotoProviderAdapter`)**:
  - **Connected API Providers** (`Adobe Lightroom`, `Microsoft OneDrive`, `Google Drive`): Authenticate via OAuth 2.0 to support direct photo uploads into designated albums/folders AND read thumbnails/EXIF timestamps to consolidate photos across participants into a single **chronological day-grouped photo grid** (`Day 1`, `Day 2`, ...) inside Trippy.
  - **Link-Only Providers** (`Google Photos`, `Amazon Photos`, `Apple iCloud`, `Other`): Account honestly for third-party API restrictions (Google Photos March 2025 shared-album API removal; Amazon Photos lack of public API) by displaying rich Album Cards at the top of the Photo Hub with provider badge, owning party, and 1-tap launch into the native app or browser.
- **Native OS "Share with Trippy" Photo Routing (Android & iOS)**: Register Trippy as an OS share target for single or multiple images so users can select photos in any app, tap **Share -> Trippy**, auto-target their currently active `In-Trip` trip (or pick another trip), and upload directly to the designated connected album (or trigger a 1-tap album handoff for link-only providers).
- **Stage-Aware Post-Trip Prominence**: Leverage the automatic 3-stage lifecycle from `travel-wallet-and-trip-stages` to surface the **Photo Hub** icon prominently in the top AppBar during `Post-Trip` (while keeping it tucked in the 3-dots menu during `Planning` and `In-Trip` so it never competes with the `In-Trip` Doc Wallet).
- **Strict Separation from Offline Document Cache**: Keep photo thumbnails strictly separate from `OfflineSyncService`'s Travel Wallet cache so high-volume vacation photos never bloat offline storage or crowd out boarding passes and visas.
- **Out of Scope**: Building Trippy's own raw photo cloud storage or editing suite; unofficial/ToS-violating scrapers for Amazon Photos or Google Photos shared albums; Travel Wallet documents (handled by `travel-wallet-and-trip-stages`).

## Capabilities

### New Capabilities
- `photo-sharing`: Group Photo Hub, multi-participant album designation, pluggable external provider adapters (Lightroom, OneDrive, Google Drive direct upload & day-grouped consolidation; Google Photos, Amazon Photos, iCloud link cards), and native OS `Share with Trippy` ingestion.

### Modified Capabilities
- `trip-management`: Surfaces the Photo Hub shortcut automatically in the active trip top AppBar during `Post-Trip` stage (and inside the 3-dots menu during `Planning` and `In-Trip`).
- `group-trips`: Allows Group Trip participants to designate a primary Group Album and link individual party albums with group visibility.

## Impact

- **Platforms**: Android & iOS (native OS Share Sheet intent receiver for `image/*`), Web & Desktop (Photo Hub viewing, album linking, and OAuth provider connection).
- **Firestore Schema & Rules (Non-Breaking Additive)**: Adds `/trips/{tripId}/photo_albums/{albumId}` and `/trip_groups/{groupId}/photo_albums/{albumId}` storing only lightweight album metadata (provider, title, external URL/folder ID, owner party, primary flag, visibility)—never raw photo binaries. Requires additive rules in `firestore.rules`.
- **External OAuth Integrations**: Registers OAuth 2.0 clients for Adobe Lightroom Cloud API, Microsoft Graph (OneDrive), and Google Drive API, storing user OAuth tokens securely on-device (never exposed to other group members).
- **Offline & MCP**: Photo album links are readable offline from Firestore persistence, while remote photo thumbnails load on demand without bloating `AttachmentCacheService`; MCP `trippy_get_trip_details` includes linked photo album titles and URLs.
