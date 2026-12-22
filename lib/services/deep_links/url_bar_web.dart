import 'package:web/web.dart' as web;

/// Shows the plain app address again, without loading the page anew.
void resetUrlBar() => web.window.history.replaceState(null, '', '/');

/// Goes to another page. This one is not kept in the history, because what it
/// asked was answered.
void leaveTo(Uri address) => web.window.location.replace('$address');

/// Loads the page again. The site asks browsers to check every file, so this
/// starts the newest version.
void reloadPage() => web.window.location.reload();
