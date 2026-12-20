import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import '../services/deep_links/url_bar.dart';
import 'trip_providers.dart';

/// Where invite links lead. Must match the host in AndroidManifest.xml.
const appWebOrigin = 'https://trippy-prod-4524f.web.app';

/// Where the app can be installed from. Empty while there is no public listing.
const androidStoreUrl = String.fromEnvironment('TRIPPY_ANDROID_STORE_URL');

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
    return start == null ? null : inviteCodeFromUri(start);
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

/// Creates the tokens AI assistants connect with.
class McpTokenService {
  static const serverUrl =
      'https://trippy-mcp-server-392329008088.us-central1.run.app';

  CollectionReference<Map<String, dynamic>> get _keys =>
      FirebaseFirestore.instance.collection('mcp_api_keys');

  /// Fails when offline instead of waiting for a connection: the token would
  /// not work until then.
  Future<McpAccessToken> create({
    required String userId,
    required String? userEmail,
    required String name,
  }) async {
    const patience = Duration(seconds: 10);
    await _keys
        .where('userId', isEqualTo: userId)
        .limit(1)
        .get(const GetOptions(source: Source.server))
        .timeout(patience);
    final created = McpAccessToken.generate();
    await _keys.doc(created.hash).set({
      'userId': userId,
      'userEmail': userEmail ?? '',
      'name': name,
      'tokenPrefix': '${created.token.substring(0, 14)}...',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'enabled': true,
    }).timeout(patience);
    return created;
  }

  /// Turns true once an assistant used the token.
  Stream<bool> watchUsed(String hash) => _keys
      .doc(hash)
      .snapshots()
      .map((doc) => doc.data()?['lastUsedAt'] != null);
}

final mcpTokenServiceProvider =
    Provider<McpTokenService>((ref) => McpTokenService());
