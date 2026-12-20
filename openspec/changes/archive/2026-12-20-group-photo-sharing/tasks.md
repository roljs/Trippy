# Tasks: External Photo Sharing Hub and Native Share-to-Trippy Integration

## 1. Photo Album Models, Repository, and Firestore Rules

- [x] 1.1 Implement `PhotoAlbum`, `PhotoProviderType`, `ConsolidatedPhotoItem`, and `PhotoProviderAdapter` contract with JSON/Firestore serialization; verify with unit tests in `test/models/photo_album_model_test.dart` and `flutter analyze`
- [x] 1.2 Extend `TripRepository`, `MockTripRepository`, `FirestoreTripRepository`, `firestore.rules` (via `firestore-rules-author`), and `TrippyMcpService` to store/read trip and group photo album metadata; verify with repository and MCP tests

## 2. External Provider Adapters (Lightroom, OneDrive, Google Drive, Link-Only)

- [x] 2.1 Implement secure on-device OAuth token storage and `LinkOnlyPhotoAdapter` (Google Photos, Amazon Photos, iCloud, Other) with transparent capability messaging; verify with unit tests
- [x] 2.2 Implement `LightroomPhotoAdapter` (Adobe OAuth PKCE + Lightroom Cloud API album listing, asset upload, and rendition thumbnails), `OneDrivePhotoAdapter` (Microsoft Graph shared folder upload/listing), and `GoogleDrivePhotoAdapter` (Drive v3 upload/listing) with mocked HTTP unit tests in `test/services/photos/`

## 3. Group Photo Hub UI and Post-Trip AppBar Integration

- [x] 3.1 Build `PhotoHubScreen` with Primary/Participant Album Cards, Add/Manage Album dialog (honest capability badge for link-only vs direct-upload providers), unified chronological day-grouped photo grid for connected albums, and full-screen lightbox; verify with widget tests on mobile (< 600dp) and desktop viewports
- [x] 3.2 Wire `Post-Trip` automatic AppBar Photo Hub button (and `Planning`/`In-Trip` 3-dots menu entry) into `AppNavScaffold` using `activeTripStageProvider`, ensuring strict isolation from `OfflineSyncService`; verify with widget tests and `flutter analyze`

## 4. Native OS "Share with Trippy" Integration

- [x] 4.1 Configure Android `ACTION_SEND` / `ACTION_SEND_MULTIPLE` (`image/*`) intent handling and build `ShareToTripSheet` auto-selecting the active `In-Trip` trip with background upload progress for connected adapters and 1-tap album launch fallback for link-only providers; verify with widget tests in `test/views/share_to_trip_sheet_test.dart`
- [x] 4.2 Run full `flutter analyze` and `flutter test` suite to verify zero regressions
