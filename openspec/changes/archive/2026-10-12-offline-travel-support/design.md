# Design: Full Offline Travel Support and Local Attachment Caching (Iteration #25)

## Context

Provided full offline travel readiness for both structured Firestore itinerary data and binary Firebase Storage attachments across Mobile, Desktop, and Web (see `proposal.md`).

## Goals / Non-Goals

**Goals:**
- Guarantee 1-tap trip prefetching with granular progress reporting and accurate offline-ready status.
- Open cached PDFs and documents locally without network calls on Android (`FileProvider` / `open_filex`) and Web (Blob URLs).
- Persist cached web attachments across browser reloads using IndexedDB.

**Non-Goals:**
- Background periodic silent sync while the app is closed (user-triggered prefetch and eager upload caching keep bandwidth predictable).

## Decisions

- **Platform-Abstracted Storage & Opener**: Separated `AttachmentStorage` (IO filesystem, Web IndexedDB, Memory) and `AttachmentOpener` (`open_filex` on IO, `URL.createObjectURL` on Web) behind conditional imports, fixing `url_launcher` failures on Android `file://` URIs.
- **SHA-256 URL Hashing**: Mapped remote URLs to collision-resistant, filesystem-safe local filenames while inferring file extensions and MIME types for native viewers.
- **Dual-Mode Download Fallback**: Attempts direct HTTP GET with media token first (enabled by Storage bucket `cors.json`), falling back gracefully to Firebase Storage SDK bytes download.

## Risks / Trade-offs

- [IndexedDB browser quotas can constrain large video/PDF caches on Web] → Surfaced cached storage size and explicit per-trip / global Clear File Cache controls in Offline Sync dialog and Settings.
