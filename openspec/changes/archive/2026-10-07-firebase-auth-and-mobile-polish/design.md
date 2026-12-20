# Design: Firebase Authentication, Interactive Maps, Notes/Links, and Mobile Polish (Iterations #13–#19)

## Context

Transitioned Trippy into a live Cloud Firestore application on Web and Android with Firebase Authentication, deployed schema-validating security rules, rich entity metadata (notes/links/attachments), and mobile-first ergonomics (see `proposal.md`).

## Goals / Non-Goals

**Goals:**
- Satisfy strict Firestore security rules (`request.auth != null`) seamlessly via Google Sign-In or zero-friction Guest Sign-In.
- Ensure all edit sheets, cards, calendars, and maps render cleanly on narrow Android mobile viewports without overflow or navigation-bar clipping.
- Keep `firestore.rules` schema whitelists strictly synchronized with Dart model fields.

**Non-Goals:**
- Binary file upload to Firebase Storage and clipboard image pasting (deferred to Iteration #20).
- Offline local attachment file caching (deferred to Iteration #25).

## Decisions

- **AuthGate & Auth-Guarded Providers**: Wrapped the app in `AuthGate` and guarded `userTripsProvider` against empty UIDs to eliminate premature `[cloud_firestore/permission-denied]` errors.
- **Strict Whitelist Firestore Rules**: `firestore.rules` validates allowed keys (`data.keys().hasOnly(allowed)`) on `trips`, `stays`, `flights`, and `activities`; Iteration #19 confirmed that any newly added model fields (`links`, `attachments`) must be deployed to Firestore alongside app releases.
- **Cross-Platform Map Launcher**: `MapLauncherHelper` resolves `geo:0,0?q=` on Android, Apple Maps on iOS, and Google Maps search URLs on Web/Desktop.
- **Non-Scaling Map Pins**: Decoupled pin/label screen scale from map tile zoom so zooming reveals geographic detail without blowing up overlays.

## Risks / Trade-offs

- [Embedded Day Planner Google Map panel added in Iteration #13 proved cramped on mobile and had geocoding/pixelation trade-offs] → Later retired in Iteration #28 and replaced with the multi-stop Google Maps Day Route Directions dialog.
- [Strict `hasOnly` Firestore rules reject client writes whenever new model properties are added without deploying rules] → Codified automatic rule deployment checks into `GEMINI.md` and `openspec/config.yaml`.
