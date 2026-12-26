import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'apple_browser_stub.dart'
    if (dart.library.js_interop) 'apple_browser_web.dart';

/// What the browser has to do for [ApplePage]. Replaced in tests.
abstract class AppleBrowser {
  const AppleBrowser();

  Uri get address;

  /// Shows another address of this site, without loading it.
  void showAddress(String address);

  /// Kept when the page is left, also if the answer comes to another tab
  String? get kept;
  set kept(String? value);

  /// Leaves for [address]. Completes only if the user comes back with the
  /// browser's back button.
  Future<void> leaveFor(Uri address);
}

/// Apple's answer for the page. [idToken] is null if the user canceled or it
/// did not work.
typedef AppleAnswer = ({
  String? idToken,
  String nonce,
  String? name,

  /// A guest's trips are in the account already, so only sign in
  bool moved,
  bool canceled,
});

/// Sign in with Apple in browsers on iPhone and iPad.
///
/// Firebase's own window loses track there of who was signing in, most of all
/// in browsers inside other apps ("missing initial state"). So the page itself
/// goes to Apple. Apple sends its answer to Trippy's server, which hands it on
/// to `/apple` of this site (see `TrippySignIn`), behind the `#`.
class ApplePage {
  final AppleBrowser browser;
  final DateTime Function() _now;
  const ApplePage({
    this.browser = const PageAppleBrowser(),
    this._now = DateTime.now,
  });

  static const clientId = 'com.roljs.trippy.signin';
  static const returnsTo =
      'https://trippy-mcp-server-392329008088.us-central1.run.app/apple/return';

  /// Longer than anybody needs to sign in
  static const patience = Duration(minutes: 30);

  static String _random() {
    final random = Random.secure();
    return base64Url
        .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
        .replaceAll('=', '');
  }

  /// Goes to Apple, which brings the user back to the page they are on.
  Future<void> leave({bool moved = false}) {
    final state = _random();
    final nonce = _random();
    final here = browser.address;
    browser.kept = jsonEncode({
      'state': state,
      'nonce': nonce,
      'back': here.hasQuery ? '${here.path}?${here.query}' : here.path,
      'moved': moved,
      'until': _now().add(patience).millisecondsSinceEpoch,
    });
    return browser.leaveFor(
      Uri.https('appleid.apple.com', '/auth/authorize', {
        'client_id': clientId,
        'redirect_uri': returnsTo,
        'response_type': 'code id_token',
        // Apple shares the name and email address no other way
        'response_mode': 'form_post',
        'scope': 'name email',
        'state': state,
        'nonce': '${sha256.convert(utf8.encode(nonce))}',
      }),
    );
  }

  /// The answer that this page was opened with, if any, and only once. Shows
  /// the address again that the user left from.
  AppleAnswer? takeAnswer() {
    final address = browser.address;
    if (address.path != '/apple') return null;
    Map<String, String> said = const {};
    Map<String, dynamic> kept = const {};
    try {
      said = Uri.splitQueryString(address.fragment);
      kept = jsonDecode(browser.kept ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      // Counts as no answer
    }
    browser.kept = null;
    final back = kept['back'];
    browser.showAddress(
      back is String && back.startsWith('/') && !back.startsWith('//')
          ? back
          : '/',
    );
    // An answer that nobody here asked for could be somebody else's account
    final state = kept['state'];
    final until = kept['until'];
    final asked =
        state is String &&
        state == said['state'] &&
        until is int &&
        _now().millisecondsSinceEpoch < until;
    return (
      idToken: asked ? said['id_token'] : null,
      nonce: '${kept['nonce']}',
      name: said['name'],
      moved: asked && kept['moved'] == true,
      canceled: asked && said['error'] == 'user_cancelled_authorize',
    );
  }
}
