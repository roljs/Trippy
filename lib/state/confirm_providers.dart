import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../models/access_request.dart';
import '../models/models.dart';
import '../services/deep_links/url_bar.dart';
import 'onboarding_providers.dart';
import 'travel_documents.dart';
import 'trip_providers.dart';

/// The token in a `/confirm/<token>` address, or null for any other address.
String? confirmTokenFromUri(Uri uri) {
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length != 2 || segments.first != 'confirm') return null;
  return RegExp(r'^[\w-]{20,100}$').hasMatch(segments.last)
      ? segments.last
      : null;
}

/// The change of an assistant that the page was opened for. Links to it open
/// in the browser, also on phones.
class PendingConfirmNotifier extends Notifier<String?> {
  @override
  String? build() => kIsWeb ? confirmTokenFromUri(Uri.base) : null;

  void clear() {
    state = null;
    resetUrlBar();
  }
}

final pendingConfirmProvider =
    NotifierProvider<PendingConfirmNotifier, String?>(
        PendingConfirmNotifier.new);

/// Asks the server what an assistant prepared.
class AccessRequestService {
  final http.Client client;
  AccessRequestService([http.Client? client])
      : client = client ?? http.Client();

  /// Null if there is nothing for this user, or not any more. With [use], the
  /// link ends.
  Future<AccessRequest?> open(String token,
      {required String idToken, bool use = false}) async {
    final response = await client
        .post(Uri.parse('${McpTokenService.serverUrl}/access-request'),
            headers: {
              'content-type': 'application/json',
              'authorization': 'Bearer $idToken',
            },
            body: jsonEncode({'token': token, 'use': use}))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw http.ClientException('Status ${response.statusCode}');
    }
    return AccessRequest.fromMap(
        jsonDecode(response.body) as Map<String, dynamic>);
  }
}

final accessRequestServiceProvider =
    Provider<AccessRequestService>((ref) => AccessRequestService());

/// What the user is asked, with the trip and the group as they are now. Null
/// if there is nothing to confirm.
typedef AskedChange = ({
  AccessRequest request,
  TripGroup? group,
  Trip? trip,

  /// Of the user's own account
  TravelDocument? passport,
});

final askedChangeProvider =
    FutureProvider.autoDispose<AskedChange?>((ref) async {
  final token = ref.watch(pendingConfirmProvider);
  final idToken = await ref.watch(authServiceProvider).currentUser?.getIdToken();
  if (token == null || idToken == null) return null;
  final request = await ref
      .watch(accessRequestServiceProvider)
      .open(token, idToken: idToken);
  if (request == null) return null;
  final repo = ref.watch(tripRepositoryProvider);
  final groupId = request.groupId;
  final tripId = request.tripId;
  final documentId = request.documentId;
  return (
    request: request,
    group: groupId == null ? null : await repo.getTripGroup(groupId),
    trip: tripId == null
        ? null
        : await repo.getTripById(tripId),
    passport: documentId == null
        ? null
        : (await ref.watch(passportsProvider.future))
            .where((p) => p.id == documentId)
            .firstOrNull,
  );
}, retry: (_, _) => null);
