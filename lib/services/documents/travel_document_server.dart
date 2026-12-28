import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../models/models.dart';

/// The server did not answer. What was asked may be tried again.
class DocumentsUnavailable implements Exception {}

/// The server says why something is not possible.
class DocumentProblem implements Exception {
  final String text;
  const DocumentProblem(this.text);

  @override
  String toString() => text;
}

/// It is gone, or the user may not open it any more.
class DocumentGone extends DocumentProblem {
  const DocumentGone() : super('You can\'t open this document any more.');
}

/// Where a passport of the account is used, in a trip that is not over
typedef PassportUse = ({
  String tripId,
  String title,
  List<String> countries,
  bool isForWholeTrip,
});

typedef DocumentFile = ({Uint8List bytes, String type});

/// Everything about passports and travel documents that needs the server: all
/// changes, and what only it knows.
class TravelDocumentServer {
  final String address;
  final Future<String?> Function() idToken;
  final http.Client _client;

  TravelDocumentServer(this.address,
      {required this.idToken, http.Client? client})
      : _client = client ?? http.Client();

  static const _path = '/travel-documents';

  /// Every request goes through here. Returns the body of the answer.
  @protected
  Future<Uint8List> ask(String method, String path,
      {Object? json, Uint8List? bytes, String? fileName}) async {
    final token = await idToken();
    if (token == null) throw DocumentsUnavailable();
    final request = http.Request(method, Uri.parse('$address$path'))
      ..headers['authorization'] = 'Bearer $token';
    if (json != null) {
      request
        ..headers['content-type'] = 'application/json'
        ..body = jsonEncode(json);
    }
    if (bytes != null) {
      request
        ..headers['content-type'] = 'application/octet-stream'
        ..headers['x-file-name'] = Uri.encodeComponent(fileName ?? 'file')
        ..bodyBytes = bytes;
    }
    final http.Response answer;
    try {
      answer = await http.Response.fromStream(await _client
          .send(request)
          .timeout(Duration(seconds: bytes == null ? 40 : 120)));
    } on Exception catch (e) {
      debugPrint('Travel documents: ${e.runtimeType}');
      throw DocumentsUnavailable();
    }
    switch (answer.statusCode) {
      case 200:
        return answer.bodyBytes;
      case 404:
        throw const DocumentGone();
      case 413 || 422:
        throw DocumentProblem(
            '${(jsonDecode(answer.body) as Map)['error'] ?? 'Not possible'}');
      default:
        debugPrint('Travel documents: status ${answer.statusCode}');
        throw DocumentsUnavailable();
    }
  }

  Future<Map<String, dynamic>> _do(
          String action, Map<String, Object?> fields) async =>
      jsonDecode(utf8.decode(
              await ask('POST', _path, json: {'action': action, ...fields})))
          as Map<String, dynamic>;

  Future<TravelDocument> _made(
          String action, Map<String, Object?> fields) async =>
      TravelDocument.fromMap(
          (await _do(action, fields))['document'] as Map<String, dynamic>);

  /// With the same [id], it is only added once however often this is tried.
  Future<TravelDocument> addPassport(Map<String, Object?> fields,
          {required String id}) =>
      _made('addPassport', {'fields': fields, 'id': id});

  Future<TravelDocument> addToTrip(
          String tripId, TravelDocumentKind kind, Map<String, Object?> fields,
          {required String travelerId, required String id}) =>
      _made('addToTrip', {
        'tripId': tripId,
        'kind': kind.id,
        'fields': fields,
        'travelerId': travelerId,
        'id': id,
      });

  Future<TravelDocument> change(String id, Map<String, Object?> fields,
          {bool inTrips = false}) =>
      _made('change', {'id': id, 'fields': fields, 'inTrips': inTrips});

  Future<TravelDocument> setFile(String id, Uint8List bytes, String name,
          {bool inTrips = false}) async =>
      TravelDocument.fromMap((jsonDecode(utf8.decode(await ask('PUT',
              '$_path/$id/file${inTrips ? '?inTrips=true' : ''}',
              bytes: bytes, fileName: name))) as Map)['document']
          as Map<String, dynamic>);

  Future<void> delete(String id, {bool inTrips = false}) =>
      _do('delete', {'id': id, 'inTrips': inTrips});

  /// For all countries without [countries]
  Future<TravelDocument> use(String passportId, String tripId,
          {required String travelerId, List<String>? countries}) =>
      _made('use', {
        'id': passportId,
        'tripId': tripId,
        'travelerId': travelerId,
        'countries': countries,
      });

  Future<List<PassportUse>> usesOf(String passportId) async => [
        for (final use in (await _do('uses', {'id': passportId}))['uses']
            as List<dynamic>)
          (
            tripId: use['tripId'] as String,
            title: use['title'] as String,
            countries: (use['countries'] as List).cast<String>(),
            isForWholeTrip: use['isForWholeTrip'] == true,
          ),
      ];

  /// Moves an attachment that is a passport or visa to the travel documents.
  Future<TravelDocument> move(
    String tripId, {
    required String targetType,
    required String targetId,
    required String attachment,
    required TravelDocumentKind kind,
    required String travelerId,
  }) =>
      _made('move', {
        'tripId': tripId,
        'targetType': targetType,
        'targetId': targetId,
        'attachment': attachment,
        'kind': kind.id,
        'travelerId': travelerId,
      });

  /// The traveler knows who can open their documents now.
  Future<void> acknowledge(String tripId) =>
      _do('acknowledge', {'tripId': tripId});

  /// Removes what does not belong to the trip any more. The daily job does the
  /// same, so a failure is no problem.
  Future<void> tidy(String tripId) async {
    try {
      await _do('tidy', {'tripId': tripId});
    } catch (e) {
      debugPrint('Travel documents were not tidied: ${e.runtimeType}');
    }
  }

  Future<void> removeAccount() => _do('removeAccount', const {});

  Future<PassportSecrets> secrets(String id) async {
    final found = jsonDecode(utf8.decode(await ask('GET', '$_path/$id'))) as Map;
    return (
      number: found['number'] as String?,
      birthDate: DateTime.tryParse('${found['birthDate']}'),
    );
  }

  Future<Uint8List> file(String id) => ask('GET', '$_path/$id/file');
}
