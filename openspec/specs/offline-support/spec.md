# Offline Travel Support

## Purpose

Enables reliable offline travel usage by persisting Cloud Firestore trip data locally, eagerly caching attachments across native filesystems and browser IndexedDB, and providing in-app offline document viewing and storage management.

## Requirements

### Requirement: Unlimited Firestore local persistence
The system SHALL configure Cloud Firestore local persistence with unlimited cache size at startup so previously fetched trips, stays, flights, and activities remain readable without network connectivity.

#### Scenario: View cached itinerary without internet connection
- **WHEN** a traveler opens Trippy offline after previously syncing or viewing a trip
- **THEN** the app loads the trip's days, stays, flights, and activities from local persistence without failing

### Requirement: Cross-platform local attachment caching and prefetch sync
The system SHALL prefetch and cache all trip documents and external attachments locally (filesystem cache on mobile/desktop, IndexedDB on web) keyed by SHA-256 URL hash, reporting live sync progress from 0% to 100% and accurately distinguishing Ready for Offline Travel versus Partially Cached states.

#### Scenario: Prefetch a trip for offline travel
- **WHEN** a user opens Offline Travel Mode from the Trips dashboard or active trip menu and triggers Make Available Offline
- **THEN** the system warms Firestore caches for all subcollections, downloads all attachments (with CORS-enabled Storage access), updates progress, and marks the trip Offline Ready on completion

#### Scenario: Clear offline attachment cache
- **WHEN** a user clears a trip's cache in the Offline Sync dialog or clears all cached files from Settings
- **THEN** the system deletes the stored local attachment files and updates displayed storage usage

### Requirement: In-app offline attachment preview and local file opening
The system SHALL open attachment chips inside an in-app Attachment Preview Dialog supporting zoomable/pannable offline image viewing and local file opening for PDFs and documents via native file viewers on mobile/desktop or Blob object URLs on web.

#### Scenario: Open cached PDF attachment while offline
- **WHEN** a user taps a cached PDF attachment while offline and selects View Document or Open External
- **THEN** the system opens the locally cached file via the platform viewer or browser Blob URL without attempting to load an unreachable cloud URL

#### Scenario: Tap uncached attachment while offline
- **WHEN** a user taps an attachment that has not been cached while offline
- **THEN** the system shows an actionable SnackBar informing the user that the file is unavailable offline instead of opening a broken network link

### Requirement: Offline prefetching of Group Items and shared personal details
The system SHALL include active Group Items, the user's own personal detail overlays, and peer-shared personal detail attachments in Offline Travel Mode prefetching and status tracking for any trip belonging to a Group Trip.

#### Scenario: Prefetch a group-linked trip for offline travel
- **WHEN** a user triggers Make Available Offline on a Party Trip linked to a Group Trip
- **THEN** the sync coordinator caches all opted-in Group Stays, Group Flights, Group Activities, and accessible personal/shared detail attachments so they open offline in the Attachment Preview Dialog
