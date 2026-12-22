import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/services/auth/auth_service.dart';
import 'package:trippy/state/allow_providers.dart';

/// Somebody with an account, or a guest
class FakeUser extends Fake implements User {
  @override
  final bool isAnonymous;
  FakeUser({this.isAnonymous = false});

  @override
  String get uid => 'ann';
  @override
  String? get displayName => isAnonymous ? null : 'Ann Berg';
  @override
  String? get email => isAnonymous ? null : 'ann@example.com';
  @override
  String? get photoURL => null;
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async =>
      'ann-signed-in';
}

class SignedInForTests extends AuthService {
  User? user;
  int googleSignIns = 0;
  int appleSignIns = 0;
  SignedInForTests({User? user}) : user = user ?? FakeUser();
  SignedInForTests.nobody();

  @override
  Stream<User?> get authStateChanges => Stream.value(user);
  @override
  User? get currentUser => user;
  @override
  Future<UserCredential?> signInWithGoogle() async {
    googleSignIns++;
    user = FakeUser();
    return null;
  }

  @override
  Future<UserCredential?> signInWithApple() async {
    appleSignIns++;
    user = FakeUser();
    return null;
  }
}

/// The Allow page was opened by an assistant.
class AskedToAllow extends PendingAllowNotifier {
  static const request = {'client_id': 'app_x', 'state': 's'};

  @override
  Map<String, String>? build() => request;
}
