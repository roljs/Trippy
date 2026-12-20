import 'package:web/web.dart' as web;

/// Shows the plain app address again, without loading the page anew.
void resetUrlBar() => web.window.history.replaceState(null, '', '/');
