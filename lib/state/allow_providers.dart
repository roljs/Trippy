import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'onboarding_providers.dart';

/// An assistant that asks for access, as the server describes it
typedef AssistantRequest = ({
  String name,

  /// Who gets the access; null for a program on the user's own computer
  String? website,

  /// Whether the name is what Trippy calls this website
  bool isKnown,
  bool canChange,
});

/// Something is wrong with the request itself, so trying again does not help.
class AllowRefused implements Exception {
  final String reason;
  const AllowRefused(this.reason);
}

/// The questions of an assistant in an `/allow` address, or null for others.
Map<String, String>? allowRequestFromUri(Uri uri) {
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  return segments.length == 1 && segments.single == 'allow'
      ? uri.queryParameters
      : null;
}

/// What the Allow page was opened with. Only the web app has this page.
class PendingAllowNotifier extends Notifier<Map<String, String>?> {
  @override
  Map<String, String>? build() =>
      kIsWeb ? allowRequestFromUri(Uri.base) : null;
}

final pendingAllowProvider =
    NotifierProvider<PendingAllowNotifier, Map<String, String>?>(
        PendingAllowNotifier.new);

/// Talks to the server about a request for access.
class AllowService {
  final http.Client client;
  AllowService([http.Client? client]) : client = client ?? http.Client();

  static const _patience = Duration(seconds: 20);

  static Map<String, dynamic> _read(http.Response response) {
    final Object? body;
    try {
      body = jsonDecode(response.body);
    } on FormatException {
      throw http.ClientException('Not an answer of Trippy');
    }
    if (response.statusCode == 200 && body is Map<String, dynamic>) return body;
    if (response.statusCode == 400 && body is Map) {
      throw AllowRefused('${body['error_description'] ?? ''}');
    }
    throw http.ClientException('Status ${response.statusCode}');
  }

  Future<AssistantRequest> check(Map<String, String> request) async {
    final said = _read(await client
        .get(Uri.parse('${McpTokenService.serverUrl}/authorize/check')
            .replace(queryParameters: request))
        .timeout(_patience));
    return (
      name: said['name'] as String,
      website: said['website'] as String?,
      isKnown: said['known'] == true,
      canChange: said['canChange'] == true,
    );
  }

  /// Gives the answer of the user, and returns where to go next.
  Future<Uri> answer(Map<String, String> request, {String? idToken}) async {
    final said = _read(await client
        .post(Uri.parse('${McpTokenService.serverUrl}/authorize/answer'),
            headers: {
              'content-type': 'application/json',
              if (idToken != null) 'authorization': 'Bearer $idToken',
            },
            body: jsonEncode({'request': request, 'allow': idToken != null}))
        .timeout(_patience));
    final to = Uri.parse(said['to'] as String);
    if (to.scheme != 'https' && to.scheme != 'http') {
      throw const AllowRefused('The app cannot be answered.');
    }
    return to;
  }
}

final allowServiceProvider = Provider<AllowService>((ref) => AllowService());

final assistantRequestProvider =
    FutureProvider.autoDispose<AssistantRequest>((ref) {
  final request = ref.watch(pendingAllowProvider);
  return ref.watch(allowServiceProvider).check(request ?? const {});
}, retry: (_, _) => null);
