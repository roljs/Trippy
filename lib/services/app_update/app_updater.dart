import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../deep_links/url_bar.dart';

/// What came of looking for a newer version
enum UpdateOutcome {
  /// This is the newest version
  upToDate,

  /// The newer version is being installed or loaded, and the app restarts
  updating,

  /// The user chose not to update now
  declined,

  /// This copy was not installed from the store, which alone can update it
  notFromStore,

  /// Offline, or the store did not answer
  failed,
}

/// Finds out whether a newer version is there, and starts it right away.
class AppUpdater {
  final http.Client _client;
  final Future<int> Function() _ownBuild;

  AppUpdater({http.Client? client, Future<int> Function()? ownBuild})
    : _client = client ?? http.Client(),
      _ownBuild = ownBuild ?? _buildNumber;

  static Future<int> _buildNumber() async =>
      int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;

  /// Only the website and the app from Google Play can update themselves.
  static bool get canUpdate =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.android;

  Future<UpdateOutcome> update() => kIsWeb ? updatePage() : updateFromPlay();

  /// Whether a newer version is there, without starting it. False when that
  /// can't be found out.
  Future<bool> hasNewer() async {
    if (!canUpdate) return false;
    try {
      if (kIsWeb) return (await _newestOnWebsite() ?? 0) > await _ownBuild();
      final info = await InAppUpdate.checkForUpdate();
      return info.updateAvailability == UpdateAvailability.updateAvailable ||
          info.updateAvailability ==
              UpdateAvailability.developerTriggeredUpdateInProgress;
    } catch (e) {
      debugPrint('Could not look for a newer version: $e');
      return false;
    }
  }

  /// The build that the website names in version.json; null if it can't be
  /// read
  Future<int?> _newestOnWebsite() async {
    final answer = await _client
        .get(
          Uri.base.resolve(
            '/version.json?at=${DateTime.now().millisecondsSinceEpoch}',
          ),
        )
        .timeout(const Duration(seconds: 10));
    if (answer.statusCode != 200) return null;
    return int.tryParse('${(jsonDecode(answer.body) as Map)['build_number']}');
  }

  /// The website names its newest version in version.json.
  @visibleForTesting
  Future<UpdateOutcome> updatePage() async {
    try {
      final newest = await _newestOnWebsite();
      if (newest == null) return UpdateOutcome.failed;
      if (newest <= await _ownBuild()) return UpdateOutcome.upToDate;
      reloadPage();
      return UpdateOutcome.updating;
    } catch (e) {
      debugPrint('Could not look for a newer version: $e');
      return UpdateOutcome.failed;
    }
  }

  /// Google Play shows the update on its own screen, then restarts the app.
  @visibleForTesting
  Future<UpdateOutcome> updateFromPlay() async {
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable &&
          info.updateAvailability !=
              UpdateAvailability.developerTriggeredUpdateInProgress) {
        return UpdateOutcome.upToDate;
      }
      return switch (await InAppUpdate.performImmediateUpdate()) {
        AppUpdateResult.success => UpdateOutcome.updating,
        AppUpdateResult.userDeniedUpdate => UpdateOutcome.declined,
        AppUpdateResult.inAppUpdateFailed => UpdateOutcome.failed,
      };
    } on PlatformException catch (e) {
      debugPrint('Google Play could not look for updates: ${e.code}');
      // Play answers this way for copies it did not install
      final message = e.message ?? '';
      return message.contains('NOT_OWNED') ||
              message.contains('API_NOT_AVAILABLE')
          ? UpdateOutcome.notFromStore
          : UpdateOutcome.failed;
    } on MissingPluginException {
      return UpdateOutcome.notFromStore;
    }
  }
}

final appUpdaterProvider = Provider<AppUpdater>((ref) => AppUpdater());

/// Whether a newer version waits to be installed. Looks when Trippy opens, and
/// again when it comes back after a while away. A newer version restarts
/// Trippy, which then finds nothing newer, so the dot goes away by itself.
class UpdateWaitingNotifier extends Notifier<bool> {
  /// How long Trippy may be away before it looks again
  static const away = Duration(hours: 1);

  DateTime? _lookedAt;

  @override
  bool build() {
    if (!AppUpdater.canUpdate) return false;
    final back = AppLifecycleListener(
      onResume: () {
        final at = _lookedAt;
        if (at == null || DateTime.now().difference(at) >= away) look();
      },
    );
    ref.onDispose(back.dispose);
    Future.microtask(look);
    return false;
  }

  Future<void> look() async {
    _lookedAt = DateTime.now();
    final newer = await ref.read(appUpdaterProvider).hasNewer();
    if (ref.mounted) state = newer;
  }

  /// After the user looked and found the newest version
  void upToDate() => state = false;
}

final updateWaitingProvider = NotifierProvider<UpdateWaitingNotifier, bool>(
  UpdateWaitingNotifier.new,
);
