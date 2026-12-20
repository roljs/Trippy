# Design: External Photo Sharing Hub and Native Share-to-Trippy Integration

## Context

See `proposal.md` for motivation and scope. Rather than duplicating cloud photo storage inside Firebase Storage, Trippy acts as a lightweight **Photo Hub & Share Router** connecting trips and Group Trips to the external photo services travelers already use—while respecting current third-party provider API realities (Adobe Lightroom Cloud API, Microsoft OneDrive Graph API, and Google Drive API support third-party upload/read; Google Photos March 2025 API lockdown removed `photoslibrary.sharing` and shared-album uploads; Amazon Photos offers no public third-party API).

## Goals / Non-Goals

**Goals:**
- Provide a single, clean Group Photo Hub consolidating everyone's trip albums without hosting raw images in Trippy.
- Enable frictionless native OS `Share -> Trippy` photo uploading for Adobe Lightroom, Microsoft OneDrive, and Google Drive.
- Keep `OfflineSyncService` lean and fast by never bundling remote photo libraries into Travel Wallet document prefetching.

**Non-Goals:**
- Hosting raw user photo albums inside Firebase Storage.
- Using unofficial/cookie-scraping workarounds for Amazon Photos or Google Photos shared albums.

## Decisions

### 1. Firestore Schema (Metadata Only)
```text
/trips/{tripId}/photo_albums/{albumId}             # Solo or personal party albums
/trip_groups/{groupId}/photo_albums/{albumId}      # Group-level designated & party albums
  - id, title, provider ('lightroom' | 'onedrive' | 'google_drive' | 'google_photos' | 'amazon_photos' | 'icloud' | 'other')
  - capabilities: 'connected_rw' | 'link_only'
  - webUrl: String                                 # Public/shared album web URL for 1-tap open
  - externalAlbumId: String?                       # Provider album/folder ID for API calls
  - ownerTripId, ownerUserId, ownerPartyName
  - isPrimary: bool
  - isSharedWithGroup: bool
  - createdAt, updatedAt
```
- **Firestore Security Rules** (via `firestore-rules-author`):
  - `/trips/{tripId}/photo_albums/{albumId}`: readable by Trip members (and group peers if `isSharedWithGroup == true`); writable by Trip Editors/Owners.
  - `/trip_groups/{groupId}/photo_albums/{albumId}`: readable by any `trip_groups/{groupId}.memberUserIds`; writable/deletable by owning party editors (or group creator for toggling `isPrimary`).

### 2. Pluggable `PhotoProviderAdapter` Contract
```dart
abstract class PhotoProviderAdapter {
  PhotoProviderType get provider;
  bool get supportsDirectUpload;
  bool get supportsConsolidatedFeed;
  Future<bool> isConnected();
  Future<void> connectOAuth();
  Future<List<ExternalAlbumSummary>> listUserAlbums();
  Future<List<ConsolidatedPhotoItem>> fetchAlbumPhotos(String externalAlbumId);
  Future<void> uploadPhotos({
    required String externalAlbumId,
    required List<SharedMediaFile> files,
    void Function(int completed, int total)? onProgress,
  });
}
```
- **Adapters in Scope**:
  1. `LightroomPhotoAdapter`: Adobe OAuth 2.0 (`adobe_auth` / PKCE) + Lightroom Cloud API (`/v2/catalog`, `/v2/albums`, pre-signed asset uploads, rendition thumbnails).
  2. `OneDrivePhotoAdapter`: Microsoft identity platform PKCE OAuth + Microsoft Graph (`/me/drive/items/{folderId}/children`, simple `PUT` < 4MB & upload sessions >= 4MB, thumbnail URLs).
  3. `GoogleDrivePhotoAdapter`: Google OAuth (`drive.file` / folder-scoped access) + Google Drive v3 multipart upload & thumbnail listing.
  4. `LinkOnlyPhotoAdapter`: Handles `google_photos`, `amazon_photos`, `icloud`, and `other` cleanly via `url_launcher` with honest capability labels.
- **Credential Storage**: OAuth refresh/access tokens stay strictly in platform secure storage (`flutter_secure_storage`) on the user's own device—never stored in Firestore.

### 3. Consolidated Chronological Photo Grid
- When the user opens `PhotoHubScreen`:
  1. Top strip displays **Linked Album Cards** (Primary album highlighted + all participant albums, each 1-tap openable in browser/native app).
  2. Below, for every album backed by a connected `supportsConsolidatedFeed` adapter (where the user has OAuth access or a readable shared folder), `PhotoHubController` fetches lightweight `ConsolidatedPhotoItem` lists (`thumbnailUrl`, `fullUrl`, `capturedAt`, `albumTitle`, `ownerPartyName`), merges and sorts them chronologically by `capturedAt`, and groups them under Trip Day headers (`Day 1 - Oct 1`, `Day 2 - Oct 2`, ...).
  3. Thumbnails use transient HTTP caching (separate from `AttachmentCacheService`).

### 4. Native OS "Share with Trippy" Receiver
- Integrate `receive_sharing_intent` (Android `ACTION_SEND` / `ACTION_SEND_MULTIPLE` for `image/*` in `AndroidManifest.xml`; iOS Share Extension contract for future iOS builds).
- When incoming images arrive:
  - Open `ShareToTripSheet`: defaults to the active `In-Trip` trip (using `activeTripStageProvider` from Change #2), else the most recently opened trip.
  - Displays the trip's Primary album (or lets user switch to another album linked to that trip).
  - If connected & writable: uploads via `PhotoProviderAdapter.uploadPhotos(...)` with per-file progress bar and completion SnackBar.
  - If link-only: informs the user clearly and offers 1-tap `Open Album` handoff.

### 5. Offline & MCP Parity
- **Offline**: Album metadata & web URLs persist automatically via Firestore local persistence; Photo Hub displays an offline notice for live thumbnail feeds without impacting `OfflineSyncService` Travel Wallet cache.
- **MCP**: `trippy_get_trip_details` appends `photoAlbums: [{title, provider, webUrl, isPrimary, ownerPartyName}]` so AI assistants can reference trip photo links.

## Risks / Trade-offs

- [Adobe Lightroom shared album write permissions require contributors to have Adobe accounts with album contribution access] → Surface a clear "Connect Adobe Account" prompt when a user selects a Lightroom album as their upload target, and allow each participant to upload to their own connected album if they don't share one Adobe catalog.
- [OAuth app review / redirect URIs across Web and Android for Adobe, Microsoft, and Google Drive] → Implement `PhotoProviderAdapter` behind clean DI + mock adapters so the UI, Share Sheet, and consolidation logic can be developed and tested independently of live OAuth credentials, enabling providers incrementally (starting with Lightroom + OneDrive + Google Drive).

## Implementation Notes

- **Shared albums live on the group.** A shared album is stored only under `/trip_groups/{id}/photo_albums`, and a private one only under its trip. Other parties never read a trip's own albums. Leaving or dissolving a group moves a party's albums back to its trip.
- **No stored `capabilities`.** What a service can do comes from its adapter in the app, so a stored value could only become wrong.
- **Own Android share receiver.** `MainActivity` takes shared images directly instead of using `receive_sharing_intent`. An iOS Share Extension is not built, as there is no iOS build yet.
- **Adapters need app registrations.** Lightroom, OneDrive and Google Drive act as plain links until a build has their client IDs (see `docs/photo-providers.md`). They are tested against recorded answers, not live accounts.
- **Google Drive** uses `drive.file`, so it only sees photos Trippy added itself.
