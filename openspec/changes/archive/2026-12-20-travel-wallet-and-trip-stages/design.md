# Design: Travel Wallet and Automatic Trip Stages

## Context

See `proposal.md` for motivation and scope. Trippy currently stores attachments as `List<String>` (`"Label|URL"`) inside `Trip`, `Activity`, `Stay`, and `Flight`, rendered at the bottom of edit sheets via `NotesAndAttachmentsSection` and opened via `AttachmentPreviewDialog` backed by `AttachmentCacheService`. This change elevates attachments to first-class travel documents and introduces an automatic 3-stage trip lifecycle (`Planning`, `In-Trip`, `Post-Trip`) shared with `group-photo-sharing` (which leverages the `Post-Trip` stage for prominent Photo Hub access).

## Goals / Non-Goals

**Goals:**
- Provide instant 1-tap access to boarding passes, visas, hotel confirmations, and tickets during active travel while preserving a lean AppBar before and after the trip.
- Eliminate scrolling past form fields to open an attachment inside Flight, Stay, and Activity sheets.
- Maintain 100% backward compatibility with existing Firestore documents, `TripBundle` JSON exports, and MCP server tools.

**Non-Goals:**
- Apple Wallet / Google Wallet `.pkpass` cryptographic signing (users upload PDFs/screenshots/images directly).
- Storing vacation photo galleries in the Travel Wallet (photos are handled separately in `group-photo-sharing`).

## Decisions

### 1. Automatic `TripStage` Computation
- Pure derived Riverpod provider `activeTripStageProvider(Trip)` computing:
  - `nowDate = DateTime(now.year, now.month, now.day)`
  - `inTripStart = effectiveStartDate.subtract(const Duration(days: 1))` (surfaces Wallet 24h prior for online check-in and airport departure)
  - `nowDate < inTripStart` → `TripStage.planning`
  - `nowDate <= effectiveEndDate` → `TripStage.inTrip`
  - `nowDate > effectiveEndDate` → `TripStage.postTrip`
- Uses the trip's effective date range (respecting expanded Group Days when linked to a Group Trip).

### 2. Backward-Compatible Attachment Metadata Schema
- Keep existing `attachments: List<String>` untouched (`"Label|URL"` or raw URL) so older app builds, legacy JSON imports, and MCP clients continue working without breaking changes.
- Add optional `attachmentMeta: Map<String, Map<String, dynamic>>` on `Trip`, `Activity`, `Stay`, `Flight`, and `GroupPartyDetails`, keyed by SHA-256 hash of the attachment URL:
  ```json
  {
    "<urlHash>": {
      "category": "boarding_pass | visa | hotel_confirmation | ticket | id_passport | insurance | other",
      "isPinned": true,
      "mimeType": "application/pdf"
    }
  }
  ```
- **Smart Default Category Inference**: When `attachmentMeta` is absent, infer category from parent entity (`Flight` → `boarding_pass`, `Stay` → `hotel_confirmation`, `Activity` → `ticket`, `Trip` → `other`).
- **Firestore Security Rules**: Add optional `attachmentMeta` (map validation) to allowed keys in `isValidTrip`, `isValidStay`, `isValidFlight`, `isValidActivity`, and `party_details` via `firestore-rules-author`.

### 3. Travel Wallet Aggregation & "Right Now / Today" Ranking
- Pure Riverpod provider `activeTripWalletDocumentsProvider` aggregates `WalletDocument` entries from:
  1. Active `Trip` attachments
  2. Active `Flights`, `Stays`, and `Activities` (personal + opted-in Group Items)
  3. User's own `party_details` and peer-shared `party_details` (when in a Group Trip)
- **"Right Now / Today" Spotlight Rules**:
  - Any document with `isPinned == true` (e.g., Visa, Passport copy, Insurance)
  - Any Flight attachment departing or arriving today or within the next 24 hours
  - Any Stay attachment with check-in today or spanning tonight
  - Any Activity attachment scheduled for today
- **Offline Integration**: Each `WalletDocument` resolves cached status via `AttachmentCacheService.isCached(url)` to show an instant green Offline Ready icon; tapping opens the upgraded swipeable full-screen `AttachmentPreviewDialog`.

### 4. Revamped Entity Sheet Layout (`Details | Docs & Links`)
- Add a sleek 2-tab header (`Details` | `Docs & Links (N)`) to `AddFlightSheet`, `AddStaySheet`, and `AddActivitySheet`.
- In `AddActivitySheet`, remove the redundant collapsible `Links and Attachments` section from the `Details` tab once promoted to the `Docs & Links` tab (keeping `Notes & Tips` + fullscreen toggle on `Details`).
- Render attachments as visual cards (image thumbnail preview from cache/network or color-coded PDF/Doc card with category selector, pin toggle, friendly name edit, and 1-tap open) instead of tiny text chips.

### 5. MCP Server Parity
- `TrippyMcpService` continues accepting `"Label|URL"` and `{"label", "url"}` and optionally accepts `category` and `isPinned` fields in structured attachment objects, persisting them into `attachmentMeta`.

## Risks / Trade-offs

- [Users planning a trip might wonder where the Doc Wallet went during `Planning` stage] → Keep `Travel Wallet (Docs)` clearly labeled with a document count badge inside the top-right 3-dots menu during `Planning` and `Post-Trip`, and highlight its automatic appearance in the Welcome Tour.
- [Large PDFs/images rendered as thumbnails in lists could cause jank] → Decode thumbnails lazily from `AttachmentCacheService` local bytes with memory-bounded `cacheWidth` on `Image.memory` / `Image.network`.
