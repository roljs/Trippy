import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import 'apple_page.dart';

/// A guest's trips could not be taken to the Google account. The guest stays
/// signed in, with everything.
class GuestNotKept implements Exception {
  const GuestNotKept();
}

/// What became of a guest's trips on signing in with Google
enum GuestOutcome {
  /// There was no guest
  none,

  /// The guest account became the Google account
  became,

  /// The Google account was in Trippy already, and has the guest's trips now
  moved,
}

class AuthService {
  final FirebaseAuth? _customAuth;

  /// Where the server takes a guest's trips to an account that exists
  final Uri keepGuestAt;

  final ApplePage _applePage;

  /// Whether signing in with Apple on another page did not work, until the
  /// sign-in screen has said so
  static bool appleFailed = false;

  /// What became of the guest on the last sign-in
  GuestOutcome lastGuest = GuestOutcome.none;

  AuthService({
    FirebaseAuth? firebaseAuth,
    Uri? keepGuestAt,
    this._applePage = const ApplePage(),
  }) : _customAuth = firebaseAuth,
      keepGuestAt =
          keepGuestAt ??
          Uri.parse(
            'https://trippy-mcp-server-392329008088.us-central1.'
            'run.app/account/keep-guest',
          );

  FirebaseAuth? get _auth {
    if (_customAuth != null) return _customAuth;
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  Stream<User?> get authStateChanges {
    try {
      final auth = _auth;
      if (auth == null) return const Stream.empty();
      return auth.authStateChanges();
    } catch (_) {
      return const Stream.empty();
    }
  }

  User? get currentUser {
    try {
      return _auth?.currentUser;
    } catch (_) {
      return null;
    }
  }

  static const String _serverClientId =
      '392329008088-cc3p9vbfg1lr70at96cf5r4vr2lhv6qs.apps.googleusercontent.com';

  static Future<void>? _googleSignInReady;

  /// Google's plugin must be set up exactly once before any use of it.
  static Future<void> ensureGoogleSignInInitialized() =>
      _googleSignInReady ??= GoogleSignIn.instance
          .initialize(
            clientId: kIsWeb ? _serverClientId : null,
            serverClientId: kIsWeb ? null : _serverClientId,
          )
          .onError<Object>((error, stack) {
            _googleSignInReady = null;
            return Future.error(error, stack);
          });

  /// Sign in using Google Account. A guest keeps their trips: the guest
  /// account becomes the Google account, or, if that one is in Trippy already,
  /// the trips move to it. Throws [GuestNotKept] if they could not, and the
  /// guest stays signed in.
  Future<UserCredential?> signInWithGoogle() async {
    final auth = _auth;
    if (auth == null) {
      throw StateError('Firebase is not initialized');
    }
    lastGuest = GuestOutcome.none;
    final guest = (auth.currentUser?.isAnonymous ?? false)
        ? auth.currentUser
        : null;
    try {
      if (kIsWeb) {
        final GoogleAuthProvider authProvider = GoogleAuthProvider();
        // Somebody who is signed in wants another account
        if (!(auth.currentUser?.isAnonymous ?? true)) {
          authProvider.setCustomParameters({'prompt': 'select_account'});
        }
        if (guest != null) {
          try {
            final became = await guest.linkWithPopup(authProvider);
            lastGuest = GuestOutcome.became;
            return became;
          } on FirebaseAuthException catch (e) {
            final credential = e.credential;
            if (!_isTaken(e) || credential == null) rethrow;
            return await _moveGuest(auth, guest, credential);
          }
        }
        return await auth.signInWithPopup(authProvider);
      } else {
        await ensureGoogleSignInInitialized();
        final GoogleSignInAccount googleUser = await GoogleSignIn.instance
            .authenticate();
        final GoogleSignInAuthentication googleAuth = googleUser.authentication;

        final AuthCredential credential = GoogleAuthProvider.credential(
          idToken: googleAuth.idToken,
        );

        if (guest != null) {
          try {
            final became = await guest.linkWithCredential(credential);
            lastGuest = GuestOutcome.became;
            return became;
          } on FirebaseAuthException catch (e) {
            if (!_isTaken(e)) rethrow;
            return await _moveGuest(auth, guest, e.credential ?? credential);
          }
        }
        return await auth.signInWithCredential(credential);
      }
    } catch (e) {
      debugPrint('Error during Google Sign-In: $e');
      rethrow;
    }
  }

  /// Sign in with Apple is offered on iOS, where the App Store asks for it,
  /// and on Android and the web, so that the same account opens everywhere.
  static bool get offersApple =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  static AppleAuthProvider get _apple =>
      AppleAuthProvider()
        ..addScope('email')
        ..addScope('name');

  /// Sign in with Apple, where [offersApple]. A guest keeps their trips, as with
  /// [signInWithGoogle].
  Future<UserCredential?> signInWithApple() async {
    final auth = _auth;
    if (auth == null) {
      throw StateError('Firebase is not initialized');
    }
    lastGuest = GuestOutcome.none;
    final guest = (auth.currentUser?.isAnonymous ?? false)
        ? auth.currentUser
        : null;
    try {
      if (_leavesForApple) return await _leaveForApple();
      if (guest != null) {
        try {
          final became = kIsWeb
              ? await guest.linkWithPopup(_apple)
              : await guest.linkWithProvider(_apple);
          lastGuest = GuestOutcome.became;
          return became;
        } on FirebaseAuthException catch (e) {
          final credential = e.credential;
          if (!_isTaken(e) || credential == null) rethrow;
          return await _moveGuest(
            auth,
            guest,
            credential,
            again: () => _askApple(auth),
          );
        }
      }
      return await _askApple(auth);
    } catch (e) {
      debugPrint('Error during Apple Sign-In: $e');
      rethrow;
    }
  }

  /// Whether the page itself has to go to Apple; see [ApplePage]
  static bool get _leavesForApple =>
      kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// The answer arrives in [finishApple], after the page was loaded again.
  Future<UserCredential> _leaveForApple({bool moved = false}) async {
    await _applePage.leave(moved: moved);
    throw FirebaseAuthException(code: 'canceled');
  }

  /// Signs in with what Apple said to the page. Never throws: the user gets
  /// the page they left from, and [appleFailed] says if it did not work.
  Future<void> finishApple(AppleAnswer answer) async {
    final auth = _auth;
    if (auth == null) return;
    lastGuest = GuestOutcome.none;
    try {
      final before = await auth.authStateChanges().first;
      final guest = (before?.isAnonymous ?? false) ? before : null;
      final idToken = answer.idToken;
      if (idToken == null) {
        // This guest has no trips left; see [signInAfterMove]
        if (answer.moved && guest != null) await auth.signOut();
        appleFailed = !answer.canceled;
        return;
      }
      final credential = OAuthProvider(
        'apple.com',
      ).credential(idToken: idToken, rawNonce: answer.nonce);
      UserCredential signedIn;
      if (guest != null && !answer.moved) {
        try {
          signedIn = await guest.linkWithCredential(credential);
          lastGuest = GuestOutcome.became;
        } on FirebaseAuthException catch (e) {
          if (!_isTaken(e)) rethrow;
          signedIn = await _moveGuest(
            auth,
            guest,
            e.credential ?? credential,
            again: () => _leaveForApple(moved: true),
          );
        }
      } else {
        signedIn = await auth.signInWithCredential(credential);
      }
      // Apple tells the name only the first time
      final name = answer.name;
      final user = signedIn.user;
      if (name != null && user != null && (user.displayName ?? '').isEmpty) {
        await user.updateDisplayName(name);
      }
    } catch (e) {
      debugPrint('Could not finish the Apple sign-in: $e');
      appleFailed = auth.currentUser?.isAnonymous ?? true;
    }
  }

  static Future<UserCredential> _askApple(FirebaseAuth auth) => kIsWeb
      ? auth.signInWithPopup(_apple)
      : auth.signInWithProvider(_apple);

  /// Whether the user closed the sign-in window, which is not a problem to
  /// report.
  static bool isCanceled(Object error) =>
      (error is GoogleSignInException &&
          error.code == GoogleSignInExceptionCode.canceled) ||
      (error is FirebaseAuthException &&
          (error.code == 'canceled' ||
              error.code == 'web-context-canceled' ||
              error.code == 'popup-closed-by-user' ||
              error.code == 'cancelled-popup-request' ||
              error.code == 'user-cancelled'));

  /// Deletes the account for good. The user signs in again first, which
  /// Firebase asks for and which proves it is them; closing that window
  /// throws and deletes nothing. Then [removeData] takes out what is theirs,
  /// Apple is told to forget Trippy, and the account goes.
  Future<void> deleteAccount(
    Future<void> Function(String userId) removeData,
  ) async {
    final auth = _auth;
    final user = auth?.currentUser;
    if (auth == null || user == null || user.isAnonymous) {
      throw StateError('No account to delete');
    }
    final providers = {for (final p in user.providerData) p.providerId};
    Future<void> Function()? forgetApple;
    if (providers.contains('apple.com')) {
      final again = kIsWeb
          ? await user.reauthenticateWithPopup(_apple)
          : await user.reauthenticateWithProvider(_apple);
      // Each platform gets something else to tell Apple with; the web nothing
      final code = again.additionalUserInfo?.authorizationCode;
      final token = again.credential?.accessToken;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        if (token != null) forgetApple = () => auth.revokeAccessToken(token);
      } else if (!kIsWeb && code != null) {
        forgetApple = () => auth.revokeTokenWithAuthorizationCode(code);
      }
    } else if (providers.contains('google.com')) {
      if (kIsWeb) {
        await user.reauthenticateWithPopup(GoogleAuthProvider());
      } else {
        await ensureGoogleSignInInitialized();
        final google = await GoogleSignIn.instance.authenticate();
        await user.reauthenticateWithCredential(
          GoogleAuthProvider.credential(idToken: google.authentication.idToken),
        );
      }
    }

    await removeData(user.uid);

    if (forgetApple != null) {
      try {
        await forgetApple();
      } catch (e) {
        // The account goes anyway; the user can also remove Trippy in their
        // Apple Account settings.
        debugPrint('Could not revoke the Apple sign-in: $e');
      }
    }
    await user.delete();
    await signOut();
  }

  static bool _isTaken(FirebaseAuthException e) =>
      e.code == 'credential-already-in-use' ||
      e.code == 'email-already-in-use' ||
      e.code == 'account-exists-with-different-credential';

  /// The account is in Trippy already. Signs in to it on the side
  /// first, so that the server sees both, and the guest stays signed in if
  /// moving the trips doesn't work. [again] is for [signInAfterMove].
  Future<UserCredential> _moveGuest(
    FirebaseAuth auth,
    User guest,
    AuthCredential credential, {
    Future<UserCredential> Function()? again,
  }) async {
    final guestToken = await guest.getIdToken();
    final aside = await Firebase.initializeApp(
      name: 'keep-guest-${DateTime.now().microsecondsSinceEpoch}',
      options: auth.app.options,
    );
    try {
      final asideAuth = FirebaseAuth.instanceFor(app: aside);
      final account = await asideAuth.signInWithCredential(credential);
      final accountToken = await account.user?.getIdToken();
      if (guestToken == null || accountToken == null) {
        throw const GuestNotKept();
      }
      final answer = await http
          .post(
            keepGuestAt,
            headers: {
              'Authorization': 'Bearer $accountToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'guest': guestToken}),
          )
          .timeout(const Duration(seconds: 30));
      await asideAuth.signOut();
      if (answer.statusCode != 200) throw const GuestNotKept();
    } on GuestNotKept {
      rethrow;
    } catch (e) {
      debugPrint('Could not keep the guest\'s trips: $e');
      throw const GuestNotKept();
    } finally {
      await aside.delete();
    }
    final moved = await signInAfterMove(auth, credential, again);
    lastGuest = GuestOutcome.moved;
    return moved;
  }

  /// Signs in to the account that has the guest's trips now. Apple's
  /// credential works only once, and moving the trips used it, so [again] asks
  /// the user once more. If that fails too, the guest, who has no trips left,
  /// is signed out: the next try then goes straight to the account.
  @visibleForTesting
  static Future<UserCredential> signInAfterMove(
    FirebaseAuth auth,
    AuthCredential credential,
    Future<UserCredential> Function()? again,
  ) async {
    if (again == null) return auth.signInWithCredential(credential);
    try {
      return await again();
    } catch (_) {
      await auth.signOut();
      rethrow;
    }
  }

  /// Sign in anonymously as guest
  Future<UserCredential?> signInAnonymously() async {
    final auth = _auth;
    if (auth == null) {
      throw StateError('Firebase is not initialized');
    }
    try {
      return await auth.signInAnonymously();
    } catch (e) {
      debugPrint('Error during Anonymous Sign-In: $e');
      rethrow;
    }
  }

  /// Sign out
  Future<void> signOut() async {
    try {
      if (!kIsWeb) {
        try {
          await GoogleSignIn.instance.signOut();
        } catch (_) {}
      }
      await _auth?.signOut();
    } catch (e) {
      debugPrint('Error signing out: $e');
      rethrow;
    }
  }
}
