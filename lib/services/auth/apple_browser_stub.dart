import 'apple_page.dart';

/// Phone apps have Apple's own window.
class PageAppleBrowser extends AppleBrowser {
  const PageAppleBrowser();

  @override
  Uri get address => Uri();
  @override
  void showAddress(String address) {}
  @override
  String? get kept => null;
  @override
  set kept(String? value) {}
  @override
  Future<void> leaveFor(Uri address) => throw UnsupportedError('Only browsers');
}
