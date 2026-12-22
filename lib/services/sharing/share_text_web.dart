import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Opens the browser's share menu with [text]. False where there is none, so
/// the caller can copy it instead.
Future<bool> shareText(String text, {String? subject}) async {
  final navigator = web.window.navigator;
  if (!(navigator as JSObject).has('share')) return false;
  try {
    await navigator
        .share(web.ShareData(text: text, title: subject ?? ''))
        .toDart;
    return true;
  } catch (e) {
    // Closing the menu is a choice, not a failure.
    if ('$e'.contains('AbortError')) return true;
    debugPrint('Could not open the share menu: $e');
    return false;
  }
}
