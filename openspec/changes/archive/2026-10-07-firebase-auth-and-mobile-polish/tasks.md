# Tasks: Firebase Authentication, Interactive Maps, Notes/Links, and Mobile Polish (Iterations #13–#19)

## 1. Authentication and Live Firestore Integration (Iterations #15, #19)

- [x] 1.1 Implement `AuthService` (Google Sign-In + Anonymous Guest Sign-In + upgrade), `AuthGate`, `SignInScreen`, and `UserAccountButton`; verify `test/views/auth_and_user_account_test.dart`
- [x] 1.2 Deploy updated `firestore.rules` supporting `links` and `attachments` to `trippy-prod-4524f` and verify `test/repositories/firestore_trip_repository_test.dart`

## 2. Maps, Notes/Links, and Mobile UI Refinements (Iterations #13–#14, #16–#19)

- [x] 2.1 Implement `MapLauncherHelper`, `NotesAndAttachmentsSection`, Android `SafeArea` sheet padding, Flight Transfer toggle, and mobile swipe/top-bar Day Planner controls; verify `test/views/day_planner_map_and_transport_features_test.dart` and `test/views/iteration_18_enhancements_test.dart`
- [x] 2.2 Implement Calendar centered city squares, Compact mobile column layout, non-scaling Map pins with Itinerary stats dialog, mobile icon-only FABs, and double-tap Day Planner creation; verify `test/views/iteration_16_enhancements_test.dart`, `test/views/iteration_17_enhancements_test.dart`, and `test/views/iteration_19_enhancements_test.dart`
