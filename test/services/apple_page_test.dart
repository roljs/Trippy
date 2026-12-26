import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/services/auth/apple_page.dart';
import 'package:trippy/services/auth/auth_service.dart';

class _Browser extends AppleBrowser {
  @override
  Uri address;
  @override
  String? kept;
  Uri? left;
  _Browser(String address) : address = Uri.parse(address);

  @override
  void showAddress(String to) => address = address.resolve(to);
  @override
  Future<void> leaveFor(Uri address) async => left = address;
}

class _SignedIn extends Fake implements UserCredential {
  @override
  final User? user;
  _SignedIn(this.user);
}

class _User extends Fake implements User {
  final _Auth auth;
  @override
  final bool isAnonymous;
  @override
  String? displayName;
  _User(this.auth, {this.isAnonymous = false});

  @override
  Future<UserCredential> linkWithCredential(AuthCredential c) async {
    auth.log.add('link ${(c as OAuthCredential).idToken}');
    return _SignedIn(this);
  }

  @override
  Future<void> updateDisplayName(String? name) async => displayName = name;
}

class _Auth extends Fake implements FirebaseAuth {
  final log = <String>[];
  bool works = true;
  @override
  User? currentUser;

  @override
  Stream<User?> authStateChanges() => Stream.value(currentUser);
  @override
  Future<UserCredential> signInWithCredential(AuthCredential? c) async {
    if (!works) throw FirebaseAuthException(code: 'network-request-failed');
    c as OAuthCredential;
    log.add('sign in ${c.providerId} ${c.idToken} ${c.rawNonce}');
    return _SignedIn(currentUser = _User(this));
  }

  @override
  Future<void> signOut() async {
    log.add('sign out');
    currentUser = null;
  }
}

void main() {
  const start = 'https://trippy.example/allow?client_id=a%26b&state=theirs';
  late _Browser browser;
  late DateTime now;
  late ApplePage page;

  setUp(() {
    browser = _Browser(start);
    now = DateTime(2027);
    page = ApplePage(browser: browser, now: () => now);
  });
  tearDown(() => AuthService.appleFailed = false);

  void comeBack(Map<String, String> said) => browser.address = Uri.parse(
    'https://trippy.example/apple#${Uri(queryParameters: said).query}',
  );

  test('asks Apple, and comes back to the same question', () async {
    await page.leave();
    final asked = browser.left!.queryParameters;
    expect(browser.left!.host, 'appleid.apple.com');
    expect(asked['response_mode'], 'form_post');
    comeBack({'state': asked['state']!, 'id_token': 't', 'name': 'Ann Berg'});
    final answer = page.takeAnswer()!;
    expect('${browser.address}', start);
    expect(answer.idToken, 't');
    expect(answer.name, 'Ann Berg');
    expect(asked['nonce'], '${sha256.convert(utf8.encode(answer.nonce))}');
    // Only once
    comeBack({'state': asked['state']!, 'id_token': 't'});
    expect(page.takeAnswer()!.idToken, isNull);
  });

  test('takes no answer that this browser did not ask for', () async {
    comeBack({'state': 'x', 'id_token': 'somebody else'});
    expect(page.takeAnswer()!.idToken, isNull);
    expect(browser.address.path, '/');

    browser.address = Uri.parse(start);
    await page.leave();
    comeBack({'state': 'x', 'id_token': 'somebody else'});
    expect(page.takeAnswer()!.idToken, isNull);

    browser.address = Uri.parse(start);
    await page.leave();
    now = now.add(const Duration(hours: 1));
    comeBack({
      'state': browser.left!.queryParameters['state']!,
      'id_token': 'late',
    });
    expect(page.takeAnswer()!.idToken, isNull);
  });

  test('other pages have no answer', () {
    expect(page.takeAnswer(), isNull);
    expect('${browser.address}', start);
  });

  AppleAnswer said({String? token, bool moved = false, bool canceled = false}) =>
      (
        idToken: token,
        nonce: 'n',
        name: 'Ann Berg',
        moved: moved,
        canceled: canceled,
      );

  test('signs in, with the name for a new account', () async {
    final auth = _Auth();
    await AuthService(firebaseAuth: auth).finishApple(said(token: 't'));
    expect(auth.log, ['sign in apple.com t n']);
    expect(auth.currentUser!.displayName, 'Ann Berg');
    expect(AuthService.appleFailed, isFalse);
  });

  test('a guest keeps their trips', () async {
    final auth = _Auth();
    auth.currentUser = _User(auth, isAnonymous: true);
    final service = AuthService(firebaseAuth: auth);
    await service.finishApple(said(token: 't'));
    expect(auth.log, ['link t']);
    expect(service.lastGuest, GuestOutcome.became);
  });

  test('a guest whose trips moved signs in, or is signed out', () async {
    for (final (token, log) in [
      ('t', 'sign in apple.com t n'),
      (null, 'sign out'),
    ]) {
      final auth = _Auth();
      auth.currentUser = _User(auth, isAnonymous: true);
      await AuthService(firebaseAuth: auth)
          .finishApple(said(token: token, moved: true, canceled: true));
      expect(auth.log, [log]);
    }
  });

  test('says that it failed, but not when the user canceled', () async {
    final auth = _Auth()..works = false;
    final service = AuthService(firebaseAuth: auth);
    await service.finishApple(said(canceled: true));
    expect(AuthService.appleFailed, isFalse);
    await service.finishApple(said(token: 't'));
    expect(AuthService.appleFailed, isTrue);
  });
}
