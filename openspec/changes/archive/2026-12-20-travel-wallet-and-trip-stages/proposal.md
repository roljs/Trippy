# Proposal: Travel Wallet and Automatic Trip Stages

## Why

During active travel—at airport security, immigration counters, or hotel check-in—boarding passes, visas, hotel confirmations, and event tickets are the most urgent items a traveler needs, yet today attachments are buried at the bottom of scrollable edit sheets as small text chips. Meanwhile, surfacing a permanent wallet button during pre-trip planning or post-trip reflection wastes valuable mobile header real estate.

## What Changes

- **Automatic 3-Stage Trip Lifecycle (`Planning` / `In-Trip` / `Post-Trip`)**: Automatically derive each trip's active stage from today's date relative to its effective date range (`In-Trip` starts 24 hours before `startDate` through `endDate`) with zero manual mode toggles, adapting top-bar UI affordances to each stage.
- **1-Tap Aggregated Travel Wallet ("Docs")**: Introduce a dedicated Travel Wallet view surfaced automatically as a prominent 1-tap icon in the top AppBar during `In-Trip` (and accessible via the 3-dots menu during `Planning` and `Post-Trip`). Aggregates attachments from the Trip, Flights, Stays, Activities, active Group Items, and personal/shared `party_details`.
- **"Right Now / Today" Relevance Engine & Pinning**: Automatically prioritize today's boarding passes, tonight's hotel confirmation, today's ticketed activities, and user-pinned essentials (visas, passport copies, insurance) at the top of the Wallet, followed by categorized visual cards (`Flights & Boarding Passes`, `Visas & IDs`, `Stays`, `Tickets & Activities`, `Trip Docs`, `Shared by Group`) with offline-ready indicators and full-screen swipe viewing.
- **Revamped Inline Entity Attachments (`Details | Docs & Links` Tabs)**: Upgrade Flight, Stay, and Activity detail/edit sheets with a top tab bar (`Details` | `Docs & Links (N)`) rendering large visual thumbnail/PDF cards so users reach boarding passes and confirmations in one tap without scrolling down past form inputs.
- **Structured Backward-Compatible Attachment Metadata**: Extend attachment representation with optional document category (`boarding_pass`, `visa`, `hotel_confirmation`, `ticket`, `id_passport`, `insurance`, `other`), pinned flag, and MIME/thumbnail metadata while remaining 100% compatible with existing `"Label|URL"` strings and legacy JSON bundles.
- **Out of Scope**: External photo albums and native OS photo sharing (handled by `group-photo-sharing`) and Group Trip core mechanics (handled by `group-trip-collaboration`).

## Capabilities

### New Capabilities
- `travel-wallet`: Automatic 3-stage trip lifecycle (`Planning`, `In-Trip`, `Post-Trip`), 1-tap aggregated Travel Wallet with "Today" spotlight, document categorization, pinning, offline status badges, and full-screen document carousel.

### Modified Capabilities
- `notes-and-attachments`: Upgrades entity sheets to `Details | Docs & Links` tabs with visual attachment cards and structured backward-compatible attachment metadata (category, pin, MIME).
- `trip-management`: Adapts active trip top-bar affordances automatically by trip stage (`Planning` / `In-Trip` / `Post-Trip`).

## Impact

- **Platforms**: Web, Android mobile (`< 600dp` AppBar real-estate optimization, full-screen pinch-to-zoom / PDF viewing, 12dp dialog insets), and Desktop.
- **Firestore Schema & Rules (Non-Breaking Additive)**: Adds optional `attachmentMeta` map (keyed by attachment URL hash or ID storing `{category, isPinned, mimeType}`) on `Trip`, `Stay`, `Flight`, `Activity`, and `party_details` so existing `attachments: List<String>` remains 100% backward-compatible with older clients, JSON exports, and MCP tools. Requires additive whitelist update in `firestore.rules`.
- **Offline & MCP**: Travel Wallet reads live cache status from `AttachmentCacheService` / `OfflineSyncService`; MCP tools retain full compatibility with `"Label|URL"` strings and optionally accept `category`/`isPinned`.
