# Tasks: Travel Wallet and Automatic Trip Stages

## 1. Trip Stage Logic and Structured Attachment Metadata

- [x] 1.1 Implement `TripStage` (`planning`, `inTrip`, `postTrip`) and `activeTripStageProvider` (starting `inTrip` at `startDate - 1 day` through `endDate`), plus `AttachmentCategory`, `AttachmentMeta`, and backward-compatible `attachmentMeta` serialization on `Trip`, `Activity`, `Stay`, `Flight`, and `GroupPartyDetails`; verify with unit tests in `test/models/travel_wallet_model_test.dart` and `flutter analyze`
- [x] 1.2 Update `firestore.rules` (via `firestore-rules-author`) to allow optional `attachmentMeta` map on trip entities and `party_details`, and update `TrippyMcpService` to optionally read/write `category` and `isPinned`; verify with repository and MCP tests

## 2. Travel Wallet Aggregation and UI

- [x] 2.1 Implement `activeTripWalletDocumentsProvider` aggregating personal, Group Item, and accessible `party_details` attachments with `Right Now / Today` spotlight ranking and `AttachmentCacheService` offline indicators; verify with provider unit tests
- [x] 2.2 Build `TravelWalletScreen` / sheet with `Right Now / Today` spotlight, category filter chips, pin/category quick actions, group-shared badges, and swipeable full-screen offline carousel in `AttachmentPreviewDialog`; verify with widget tests on mobile (< 600dp) and desktop viewports
- [x] 2.3 Wire automatic stage-aware `AppNavScaffold` top AppBar showing the 1-tap Doc Wallet icon during `In-Trip` and placing it in the 3-dots menu during `Planning` and `Post-Trip`; verify with widget tests and `flutter analyze`

## 3. Revamped Entity Card Tabs (`Details | Docs & Links`)

- [x] 3.1 Build reusable visual `AttachmentCardGrid` widget (thumbnail/PDF cards, category picker, pin toggle, friendly name edit, upload & clipboard paste) and add `Details | Docs & Links (N)` tabs to `AddFlightSheet`, `AddStaySheet`, and `AddActivitySheet`; verify with widget tests across mobile (< 600dp) and desktop layouts
- [x] 3.2 Run full `flutter analyze` and `flutter test` suite to verify zero regressions
