import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/services/auth/auth_service.dart';

class _SignedIn extends Fake implements UserCredential {
  @override
  AdditionalUserInfo? get additionalUserInfo =>
      AdditionalUserInfo(isNewUser: false, authorizationCode: 'code');
  @override
  AuthCredential? get credential => const AuthCredential(
    providerId: 'apple.com',
    signInMethod: 'oauth',
    accessToken: 'token',
  );
}

class _AppleUser extends Fake implements User {
  final List<String> log;
  final bool closesWindow;
  _AppleUser(this.log, {this.closesWindow = false});

  @override
  String get uid => 'ann';
  @override
  bool get isAnonymous => false;
  @override
  List<UserInfo> get providerData => [
    UserInfo.fromJson({
      'providerId': 'apple.com',
      'uid': 'x',
      'isAnonymous': false,
      'isEmailVerified': true,
    }),
  ];
  @override
  Future<UserCredential> reauthenticateWithProvider(AuthProvider _) async {
    if (closesWindow) throw FirebaseAuthException(code: 'canceled');
    log.add('confirmed');
    return _SignedIn();
  }

  @override
  Future<void> delete() async => log.add('deleted');
}

class _Auth extends Fake implements FirebaseAuth {
  int withCredential = 0;
  int signOuts = 0;
  final log = <String>[];
  @override
  User? currentUser;

  @override
  Future<void> revokeAccessToken(String t) async => log.add('revoked $t');
  @override
  Future<void> revokeTokenWithAuthorizationCode(String c) async =>
      log.add('revoked $c');

  @override
  Future<UserCredential> signInWithCredential(AuthCredential? c) async {
    withCredential++;
    return _SignedIn();
  }

  @override
  Future<void> signOut() async => signOuts++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('deleting an Apple account', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    for (final (platform, what) in [
      (TargetPlatform.iOS, 'code'),
      (TargetPlatform.android, 'token'),
    ]) {
      test('confirms, removes the data, tells Apple: ${platform.name}',
          () async {
        debugDefaultTargetPlatformOverride = platform;
        final auth = _Auth();
        auth.currentUser = _AppleUser(auth.log);
        await AuthService(firebaseAuth: auth)
            .deleteAccount((id) async => auth.log.add('data of $id'));
        expect(auth.log,
            ['confirmed', 'data of ann', 'revoked $what', 'deleted']);
        expect(auth.signOuts, 1);
      });
    }

    test('closing the window deletes nothing', () async {
      final auth = _Auth();
      auth.currentUser = _AppleUser(auth.log, closesWindow: true);
      await expectLater(
        AuthService(firebaseAuth: auth)
            .deleteAccount((id) async => auth.log.add('data of $id')),
        throwsA(isA<FirebaseAuthException>()),
      );
      expect(auth.log, isEmpty);
    });
  });

  const used = AuthCredential(providerId: 'apple.com', signInMethod: 'oauth');

  group('after a guest\'s trips moved to an account', () {
    test('Google\'s credential signs in again', () async {
      final auth = _Auth();
      await AuthService.signInAfterMove(auth, used, null);
      expect(auth.withCredential, 1);
    });

    test('Apple\'s works only once, so the user is asked again', () async {
      final auth = _Auth();
      var asked = 0;
      await AuthService.signInAfterMove(auth, used, () async {
        asked++;
        return _SignedIn();
      });
      expect(asked, 1);
      expect(auth.withCredential, 0);
      expect(auth.signOuts, 0);
    });

    test('the empty guest is signed out if that fails', () async {
      final auth = _Auth();
      await expectLater(
        AuthService.signInAfterMove(
          auth,
          used,
          () async => throw FirebaseAuthException(code: 'popup-blocked'),
        ),
        throwsA(isA<FirebaseAuthException>()),
      );
      expect(auth.signOuts, 1);
    });
  });

  test('closing the sign-in window is not an error', () {
    bool canceled(String code) =>
        AuthService.isCanceled(FirebaseAuthException(code: code));
    expect(canceled('canceled'), isTrue);
    expect(canceled('popup-closed-by-user'), isTrue);
    expect(canceled('popup-blocked'), isFalse);
    expect(canceled('network-request-failed'), isFalse);
  });
}
