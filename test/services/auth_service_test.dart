import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/services/auth/auth_service.dart';

class _SignedIn extends Fake implements UserCredential {}

class _Auth extends Fake implements FirebaseAuth {
  int withCredential = 0;
  int signOuts = 0;

  @override
  Future<UserCredential> signInWithCredential(AuthCredential? c) async {
    withCredential++;
    return _SignedIn();
  }

  @override
  Future<void> signOut() async => signOuts++;
}

void main() {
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
