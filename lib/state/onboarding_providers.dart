import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import '../services/deep_links/install_invite.dart';
import '../services/deep_links/url_bar.dart';
import 'trip_providers.dart';

/// Where invite links lead. Must match the host in AndroidManifest.xml.
const appWebOrigin = 'https://trippy-prod-4524f.web.app';

/// Where the app can be installed from.
const androidStoreUrl = String.fromEnvironment('TRIPPY_ANDROID_STORE_URL',
    defaultValue:
        'https://play.google.com/store/apps/details?id=com.roljs.trippy');

/// The store page, carrying [code] for the app to find on its first start.
String storeUrlWithInvite(String storeUrl, String code) =>
    '$storeUrl${storeUrl.contains('?') ? '&' : '?'}referrer='
    '${Uri.encodeComponent('invite=${code.toUpperCase()}')}';

/// Opens the link in Trippy where it is installed, and the store page
/// otherwise.
String openInAppUrl(String storeUrl, String code) {
  final host = Uri.parse(appWebOrigin).host;
  return 'intent://$host/join/${Uri.encodeComponent(code.toUpperCase())}'
      '#Intent;scheme=https;package=com.roljs.trippy;'
      'S.browser_fallback_url='
      '${Uri.encodeComponent(storeUrlWithInvite(storeUrl, code))};end';
}

/// Whether [code] is for a group, rather than for one trip.
bool isGroupCode(String code) => code.trim().toUpperCase().startsWith('GRP-');

final _codePattern = RegExp(r'^[A-Z0-9-]{4,40}$');

/// The invite code in what somebody pasted or typed: a code, a link, or the
/// whole invitation message. Null when there is none.
String? inviteCodeIn(String text) {
  final clean = text.trim();
  if (clean.isEmpty) return null;
  final link = RegExp(r'/join/([A-Za-z0-9-]{4,40})').firstMatch(clean);
  if (link != null) return link.group(1)!.toUpperCase();
  if (_codePattern.hasMatch(clean.toUpperCase())) return clean.toUpperCase();
  final code = RegExp(r'\b([A-Za-z]{2,6}-[A-Za-z0-9]{4,12})\b')
      .allMatches(clean)
      .lastOrNull;
  return code?.group(1)!.toUpperCase();
}

String groupInviteLink(String inviteCode) =>
    '$appWebOrigin/join/${Uri.encodeComponent(inviteCode.toUpperCase())}';

/// The code in a `/join/<code>` address, or null for any other address.
String? inviteCodeFromUri(Uri uri) {
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length != 2 || segments.first != 'join') return null;
  final code = segments.last.trim().toUpperCase();
  return RegExp(r'^[A-Z0-9-]{4,40}$').hasMatch(code) ? code : null;
}

/// The invite the user followed to get here, kept through sign-in until they
/// joined or declined.
class PendingGroupInviteCodeNotifier extends Notifier<String?> {
  @override
  String? build() {
    // On the web the address has the code; on a phone the link that opened the
    // app is its first route.
    final start = kIsWeb
        ? Uri.base
        : Uri.tryParse(
            WidgetsBinding.instance.platformDispatcher.defaultRouteName);
    final code = start == null ? null : inviteCodeFromUri(start);
    // Installed from an invite link: Google Play kept the code.
    if (code == null && !kIsWeb) {
      inviteFromInstall().then((found) {
        if (found != null && ref.mounted && state == null) state = found;
      });
    }
    return code;
  }

  void open(String code) => state = code;

  void clear() {
    if (state == null) return;
    state = null;
    // Otherwise reloading the page would ask again.
    resetUrlBar();
  }
}

final pendingGroupInviteCodeProvider =
    NotifierProvider<PendingGroupInviteCodeNotifier, String?>(
        PendingGroupInviteCodeNotifier.new);

/// What an invite may show to anybody who has the link.
final groupInvitePreviewProvider = FutureProvider.autoDispose
    .family<GroupInvitePreview?, String>((ref, code) async {
  final preview =
      await ref.watch(tripRepositoryProvider).getGroupInviteByCode(code);
  return (preview?.isDissolved ?? true) ? null : preview;
});

/// A new access token. [token] exists only here: Trippy keeps just its hash.
class McpAccessToken {
  final String token;
  final String hash;

  const McpAccessToken({required this.token, required this.hash});

  factory McpAccessToken.generate() {
    final random = Random.secure();
    final hex = [
      for (var i = 0; i < 24; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    final token = 'trippy_pat_$hex';
    return McpAccessToken(
      token: token,
      hash: sha256.convert(utf8.encode(token)).toString(),
    );
  }
}

/// An assistant that signed in to Trippy, or a key for a tool that cannot.
class ConnectedAssistant {
  final String id;
  final String name;

  /// The website that received the access; null for keys
  final String? website;

  /// The first characters, to tell keys apart; null for assistants
  final String? keyPrefix;
  final DateTime? connectedAt;
  final DateTime? lastUsedAt;
  final DateTime? endsAt;
  final bool isEnabled;

  /// The name it signed in with, when that is another app's, such as Grok Bot
  /// that signs in as Cursor
  final String? signsInAs;

  const ConnectedAssistant({
    required this.id,
    required this.name,
    this.signsInAs,
    this.website,
    this.keyPrefix,
    this.connectedAt,
    this.lastUsedAt,
    this.endsAt,
    this.isEnabled = true,
  });

  factory ConnectedAssistant.fromMap(String id, Map<String, dynamic> map,
      {required bool isKey}) {
    DateTime? time(String field) {
      final value = map[field];
      return switch (value) {
        final Timestamp at => at.toDate(),
        final String text => DateTime.tryParse(text)?.toLocal(),
        _ => null,
      };
    }

    String? text(String field) {
      final value = map[field];
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }

    return ConnectedAssistant(
      id: id,
      name: text('name') ?? (isKey ? 'Access key' : 'An assistant'),
      website: isKey ? null : text('website'),
      keyPrefix: isKey ? text('tokenPrefix') ?? '' : null,
      connectedAt: time('createdAt'),
      lastUsedAt: time('lastUsedAt'),
      endsAt: time('expiresAt'),
      isEnabled: map['enabled'] != false,
    );
  }

  bool get isKey => keyPrefix != null;

  /// The same connection, shown with the name of the app behind it
  ConnectedAssistant knownAs(String other) => ConnectedAssistant(
        id: id,
        name: other,
        signsInAs: name,
        website: website,
        keyPrefix: keyPrefix,
        connectedAt: connectedAt,
        lastUsedAt: lastUsedAt,
        endsAt: endsAt,
        isEnabled: isEnabled,
      );

  bool hasEnded(DateTime now) =>
      !isEnabled || (endsAt != null && !endsAt!.isAfter(now));
}

/// What assistants and tools connect with.
class McpTokenService {
  static const serverUrl =
      'https://trippy-mcp-server-392329008088.us-central1.run.app';

  /// All an assistant needs. There is no secret in it.
  static const address = '$serverUrl/mcp';

  CollectionReference<Map<String, dynamic>> get _keys =>
      FirebaseFirestore.instance.collection('mcp_api_keys');
  CollectionReference<Map<String, dynamic>> get _connections =>
      FirebaseFirestore.instance.collection('mcp_connections');

  /// Creates a key for a tool that cannot sign in. Fails when offline instead
  /// of waiting for a connection: the key would not work until then.
  Future<McpAccessToken> create({
    required String userId,
    required String name,
    Duration validFor = const Duration(days: 90),
  }) async {
    const patience = Duration(seconds: 10);
    await _keys
        .where('userId', isEqualTo: userId)
        .limit(1)
        .get(const GetOptions(source: Source.server))
        .timeout(patience);
    final created = McpAccessToken.generate();
    final now = DateTime.now().toUtc();
    await _keys.doc(created.hash).set({
      'userId': userId,
      'name': name,
      'tokenPrefix': '${created.token.substring(0, 14)}...',
      'createdAt': now.toIso8601String(),
      'expiresAt': now.add(validFor).toIso8601String(),
      'enabled': true,
    }).timeout(patience);
    return created;
  }

  Stream<List<ConnectedAssistant>> _watch(
          CollectionReference<Map<String, dynamic>> collection, String userId,
          {required bool isKey}) =>
      collection.where('userId', isEqualTo: userId).snapshots().map(
          (found) => [
                for (final doc in found.docs)
                  ConnectedAssistant.fromMap(doc.id, doc.data(), isKey: isKey),
              ]..sort((a, b) => (b.connectedAt ?? DateTime(0))
                  .compareTo(a.connectedAt ?? DateTime(0))));

  Stream<List<ConnectedAssistant>> watchAssistants(String userId) =>
      _watch(_connections, userId, isKey: false);

  Stream<List<ConnectedAssistant>> watchKeys(String userId) =>
      _watch(_keys, userId, isKey: true);

  /// Its next request is refused.
  Future<void> disconnect(ConnectedAssistant assistant) =>
      (assistant.isKey ? _keys : _connections).doc(assistant.id).delete();
}

final mcpTokenServiceProvider =
    Provider<McpTokenService>((ref) => McpTokenService());

/// Null for guests and before signing in, who cannot connect an assistant.
final _assistantOwnerProvider = Provider<String?>((ref) {
  ref.watch(authStateChangesProvider);
  final user = ref.watch(authServiceProvider).currentUser;
  return user == null || user.isAnonymous ? null : user.uid;
});

/// Whether there is an account that an assistant can be connected to
final canConnectAssistantProvider =
    Provider<bool>((ref) => ref.watch(_assistantOwnerProvider) != null);

final connectedAssistantsProvider =
    StreamProvider.autoDispose<List<ConnectedAssistant>>((ref) {
  final userId = ref.watch(_assistantOwnerProvider);
  if (userId == null) return Stream.value(const []);
  return ref.watch(mcpTokenServiceProvider).watchAssistants(userId);
});

final accessKeysProvider =
    StreamProvider.autoDispose<List<ConnectedAssistant>>((ref) {
  final userId = ref.watch(_assistantOwnerProvider);
  if (userId == null) return Stream.value(const []);
  return ref.watch(mcpTokenServiceProvider).watchKeys(userId);
});
