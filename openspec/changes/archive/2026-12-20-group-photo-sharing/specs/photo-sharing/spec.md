# Spec Delta: Photo Sharing Hub

## Purpose

Integrates Trippy solo and group trips with external photo-sharing services (Adobe Lightroom, Microsoft OneDrive, Google Drive, Google Photos, Amazon Photos, iCloud) via a unified Group Photo Hub, chronological multi-album consolidation for API-capable providers, and native OS Share-to-Trippy photo upload routing.

## ADDED Requirements

### Requirement: Designate primary and per-participant external photo albums
The system SHALL allow Owners and Editors of a Trip or Group Trip to designate a primary shared photo album and allow any Group Trip participant party to link additional external albums (identifying provider, album title, URL or external album ID, and owning party) without hosting raw photos in Firebase Storage.

#### Scenario: Group participants link albums from multiple providers
- **WHEN** Alex designates an Adobe Lightroom shared album as the Primary Group Album and Maya links her Google Photos shared album to the same Group Trip
- **THEN** the Group Photo Hub displays both albums with provider badges, owning party labels, and a `Primary` indicator on the designated group album

### Requirement: Consolidated chronological photo grid for connected API providers
The system SHALL authenticate via OAuth 2.0 with supported API providers (`Adobe Lightroom`, `Microsoft OneDrive`, `Google Drive`) and SHALL consolidate photos from all accessible connected albums in a trip into a unified chronological grid grouped by Trip Day with uploader attribution and full-screen lightbox viewing.

#### Scenario: View consolidated photos from two connected albums grouped by Trip Day
- **WHEN** a user opens the Group Photo Hub for a trip with connected Lightroom and OneDrive albums containing photos taken across Days 1–3
- **THEN** the Photo Hub displays a unified grid sorted by capture timestamp and grouped under `Day 1`, `Day 2`, and `Day 3` headers while pinning any link-only albums (Google Photos, Amazon Photos, iCloud) as 1-tap cards at the top

### Requirement: Transparent handling of link-only photo providers
The system SHALL clearly indicate when a selected provider (`Google Photos`, `Amazon Photos`, `Apple iCloud`, or `Other`) restricts third-party shared-album APIs, rendering those albums as rich 1-tap launcher cards instead of failing silently.

#### Scenario: Link a Google Photos or Amazon Photos shared album
- **WHEN** a user adds a Google Photos or Amazon Photos album URL to a trip
- **THEN** the setup sheet transparently notes that direct background uploads and in-app consolidation are restricted by that provider and saves it as a 1-tap Album Card in the Photo Hub

### Requirement: Native OS Share-to-Trippy photo upload routing
The system SHALL register Trippy as a native mobile share target for one or more images, auto-selecting the user's currently active `In-Trip` trip (with trip/album picker fallback), uploading directly to the designated connected provider album (`Adobe Lightroom`, `Microsoft OneDrive`, or `Google Drive`) with progress notifications, or offering a 1-tap album launch fallback for link-only providers.

#### Scenario: Share multiple photos from phone gallery during an active trip
- **WHEN** a traveler selects three photos in their phone gallery during an `In-Trip` trip and taps `Share -> Trippy`
- **THEN** Trippy opens a compact upload confirmation sheet pre-selected to the active trip's designated connected album (such as Adobe Lightroom) and uploads all three photos with live progress and completion feedback

#### Scenario: Share photos when designated album is link-only
- **WHEN** a user shares photos to Trippy for a trip whose designated album is a link-only provider (such as Google Photos or Amazon Photos)
- **THEN** Trippy explains that the provider blocks direct third-party uploads and offers a 1-tap button to open the designated album app directly or switch to a connected upload provider

### Requirement: Strict isolation from Offline Travel Wallet cache
The system SHALL keep remote photo thumbnails and full-resolution images completely separate from the Travel Wallet offline document cache so vacation photos never slow down or exhaust storage reserved for boarding passes, visas, and booking confirmations.

#### Scenario: Prefetch trip for Offline Travel Mode with linked photo albums
- **WHEN** a user runs Make Available Offline on a trip with linked photo albums containing hundreds of photos
- **THEN** Offline Travel Mode caches only album metadata/links alongside trip documents without downloading remote vacation photo libraries
