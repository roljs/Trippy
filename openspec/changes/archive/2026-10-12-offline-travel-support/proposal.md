# Proposal: Full Offline Travel Support and Local Attachment Caching (Iteration #25)

## Why

Travelers frequently lose cellular connectivity on flights, trains, and abroad, making it critical that all trip schedules, confirmations, boarding passes, and PDF/image attachments remain reliably accessible offline on Web, Android, and Desktop.

## What Changes

- **Firestore Unlimited Local Persistence**: Configured Cloud Firestore at app startup with `persistenceEnabled: true` and `CACHE_SIZE_UNLIMITED`.
- **Cross-Platform Attachment Storage & Cache Service**: Built `AttachmentStorage` (filesystem `trippy_attachments_cache/` on IO, IndexedDB `trippy_offline_attachments` on Web, in-memory for tests) and `AttachmentCacheService` (SHA-256 keyed downloads, MIME/extension detection, eager caching on upload, size reporting, cache wipe).
- **Cloud Storage CORS**: Configured `cors.json` on `gs://trippy-prod-4524f.firebasestorage.app` so Web clients download attachments reliably without CORS errors.
- **Offline Sync Coordinator & Dialog**: Implemented `OfflineSyncService` (`prefetchTripForOffline`, `checkTripStatus`, `removeTripOfflineCache`) and `OfflineSyncDialog` with live 0–100% progress, accurate Ready vs Partially Cached states, dashboard Offline Ready badges, and Settings Offline Travel Storage management.
- **In-App Offline Preview & Local File Opener**: Built `AttachmentPreviewDialog` with zoomable offline image viewing, native local document opening via `open_filex` (Android `FileProvider`), Web Blob URL opening (`package:web`), and actionable offline notices for uncached files.

## Capabilities

### New Capabilities
- `offline-support`: Unlimited Firestore persistence, cross-platform local attachment caching, prefetch sync coordinator, in-app offline preview, and storage management.

### Modified Capabilities
- `notes-and-attachments`: Integrated eager local caching on upload and routed attachment chip taps to `AttachmentPreviewDialog`.
- `trip-management`: Added Offline Ready badge and 1-tap Offline Sync trigger on Trips dashboard cards and active trip header.
- `onboarding-and-settings`: Added Offline Travel Storage management card in Settings.

## Impact

- Added `lib/services/offline/` (`attachment_storage/`, `attachment_opener/`, `attachment_cache_service.dart`, `offline_sync_service.dart`), `lib/views/common/{attachment_preview_dialog,offline_sync_dialog}.dart`, `cors.json`, and tests in `test/services/offline/` and `test/views/{attachment_preview,offline_sync}_dialog_test.dart`.
- Historical source migrated from `Iterations.md` (#25).
