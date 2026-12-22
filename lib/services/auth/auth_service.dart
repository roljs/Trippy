import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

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

  /// What became of the guest on the last sign-in
  GuestOutcome lastGuest = GuestOutcome.none;

  AuthService({FirebaseAuth? firebaseAuth, Uri? keepGuestAt})
    : _customAuth = firebaseAuth,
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

  static bool _isTaken(FirebaseAuthException e) =>
      e.code == 'credential-already-in-use' ||
      e.code == 'email-already-in-use' ||
      e.code == 'account-exists-with-different-credential';

  /// The Google account is in Trippy already. Signs in to it on the side
  /// first, so that the server sees both, and the guest stays signed in if
  /// moving the trips doesn't work.
  Future<UserCredential> _moveGuest(
    FirebaseAuth auth,
    User guest,
    AuthCredential credential,
  ) async {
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
    final moved = await auth.signInWithCredential(credential);
    lastGuest = GuestOutcome.moved;
    return moved;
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
