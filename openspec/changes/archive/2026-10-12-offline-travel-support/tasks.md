# Tasks: Full Offline Travel Support and Local Attachment Caching (Iteration #25)

## 1. Local Persistence, Attachment Storage, and Sync Coordinator

- [x] 1.1 Enable Firestore unlimited persistence in `lib/main.dart`, configure Firebase Storage `cors.json`, and implement `AttachmentStorage` (IO/Web/Memory) and `AttachmentCacheService`; verify `test/services/offline/attachment_cache_service_test.dart`
- [x] 1.2 Implement `OfflineSyncService` with prefetch progress callbacks, status checks, and cache removal; verify `test/services/offline/offline_sync_service_test.dart`

## 2. Offline Preview, File Opener, and UI Integration

- [x] 2.1 Implement `AttachmentOpener` (IO `open_filex` & Web Blob URL) and `AttachmentPreviewDialog` with zoomable image preview and uncached offline warnings; verify `test/views/attachment_preview_dialog_test.dart`
- [x] 2.2 Implement `OfflineSyncDialog`, Trips dashboard Offline Ready badges, active trip AppBar button, and Settings Offline Travel Storage card; verify `test/views/offline_sync_dialog_test.dart`
