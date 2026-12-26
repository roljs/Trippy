import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'apple_page.dart';

class PageAppleBrowser extends AppleBrowser {
  const PageAppleBrowser();

  static const _key = 'trippy_apple';

  @override
  Uri get address => Uri.parse(web.window.location.href);

  @override
  void showAddress(String address) =>
      web.window.history.replaceState(null, '', address);

  @override
  String? get kept => web.window.localStorage.getItem(_key);

  @override
  set kept(String? value) => value == null
      ? web.window.localStorage.removeItem(_key)
      : web.window.localStorage.setItem(_key, value);

  @override
  Future<void> leaveFor(Uri address) {
    final back = Completer<void>();
    // Safari shows the page as it was left, still waiting
    web.window.addEventListener(
      'pageshow',
      (web.PageTransitionEvent event) {
        if (event.persisted && !back.isCompleted) back.complete();
      }.toJS,
    );
    web.window.location.assign('$address');
    return back.future;
  }
}
