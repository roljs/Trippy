import 'dart:convert';
import 'dart:io';

import '../models/models.dart';
import 'attachment_files.dart';
import 'firestore_rest_client.dart';
import 'group_store.dart';
import 'travel_document_store.dart';
import 'trippy_sign_in.dart';

/// Passports and travel documents for the app, which signs in as the user with
/// its Firebase sign-in:
///
/// - `POST /travel-documents` with an `action` and its fields
/// - `GET /travel-documents/{id}` for number and birth date
/// - `GET` and `PUT /travel-documents/{id}/file`
///
/// Keys and sign-ins of assistants do not work here.
class TravelDocumentEndpoint {
  static const path = '/travel-documents';

  final FirestoreRestClient _db;
  final DateTime Function()? _now;
  TravelDocumentEndpoint(this._db, {this._now});

  /// False if the request is not about this
  Future<bool> handle(HttpRequest request) async {
    if (request.uri.path != path && !request.uri.path.startsWith('$path/')) {
      return false;
    }
    try {
      final header =
          request.headers.value(HttpHeaders.authorizationHeader) ?? '';
      final user = header.startsWith('Bearer ')
          ? await _db.verifyIdToken(header.substring('Bearer '.length))
          : null;
      if (user == null) {
        await _answer(request, HttpStatus.unauthorized, const {
          'error': 'Sign in again.',
        });
        return true;
      }
      final documents = TravelDocumentStore(
        GroupStore(_db, userId: user['uid']!, now: _now),
        isGuest: user['guest'] == 'true',
      );
      await _route(request, documents, request.uri.pathSegments.skip(1).toList());
    } on DocumentNotFound catch (e) {
      await _answer(request, HttpStatus.notFound, {'error': e.text});
    } on ToolProblem catch (e) {
      await _answer(
          request, HttpStatus.unprocessableEntity, {'error': e.text});
    } on TooLong {
      await _answer(request, HttpStatus.requestEntityTooLarge,
          const {'error': 'Files must be under 25 MB.'});
    } on StoreUnavailable {
      await _answer(request, HttpStatus.serviceUnavailable,
          const {'error': 'Trippy could not be reached. Try again.'});
    } on FormatException {
      await _answer(request, HttpStatus.badRequest,
          const {'error': 'The request is not valid.'});
    } on TypeError {
      // A field is missing or of another type
      await _answer(request, HttpStatus.badRequest,
          const {'error': 'The request is not valid.'});
    }
    return true;
  }

  Future<void> _route(HttpRequest request, TravelDocumentStore documents,
      List<String> rest) async {
    switch ((request.method, rest)) {
      case ('GET', [final id]):
        final secrets = await documents.secrets(id);
        await _answer(request, HttpStatus.ok, {
          'number': ?secrets.number,
          'birthDate': ?TravelDocument.dateText(secrets.birthDate),
        });
      case ('GET', [final id, 'file']):
        final file = await documents.file(id);
        request.response.headers
          ..contentType = ContentType.parse(file.type)
          ..set(HttpHeaders.cacheControlHeader, 'no-store')
          ..set('X-Content-Type-Options', 'nosniff')
          ..set('Content-Disposition', 'attachment')
          ..contentLength = file.bytes.length;
        request.response.add(file.bytes);
        await request.response.close();
      case ('PUT', [final id, 'file']):
        final bytes = await readBytes(request, maxFileBytes, toTheEnd: true);
        final name = request.headers.value('x-file-name');
        final saved = await documents.setFile(id, bytes,
            name: name == null ? null : Uri.decodeComponent(name),
            inTrips: request.uri.queryParameters['inTrips'] == 'true');
        await _answer(request, HttpStatus.ok, {'document': saved.toMap()});
      case ('POST', []):
        final sent =
            jsonDecode(await readLimited(request, 64 * 1024, toTheEnd: true))
                as Map<String, dynamic>;
        await _answer(request, HttpStatus.ok, await act(documents, sent));
      default:
        await _answer(request, HttpStatus.methodNotAllowed,
            const {'error': 'Not found'});
    }
  }

  /// Does what the app asks for, and returns the answer.
  static Future<Map<String, Object?>> act(
      TravelDocumentStore documents, Map<String, dynamic> sent) async {
    final fields = sent['fields'] as Map<String, dynamic>? ?? const {};
    final inTrips = sent['inTrips'] == true;
    String text(String key) => sent[key] as String;
    TravelDocumentKind kind() =>
        TravelDocumentKind.of(sent['kind']) ??
        (throw const ToolProblem('"kind" is not valid.'));
    Map<String, Object?> made(TravelDocument d) => {'document': d.toMap()};

    switch (sent['action']) {
      case 'addPassport':
        return made(await documents.addPassport(fields,
            id: sent['id'] as String?));
      case 'addToTrip':
        return made(await documents.addToTrip(text('tripId'), kind(), fields,
            travelerId: sent['travelerId'] as String?,
            id: sent['id'] as String?));
      case 'change':
        return made(await documents.change(text('id'), fields, inTrips: inTrips));
      case 'delete':
        await documents.delete(text('id'), inTrips: inTrips);
      case 'use':
        return made(await documents.use(text('id'), text('tripId'),
            travelerId: sent['travelerId'] as String?,
            countries: sent['countries'] == null
                ? null
                : TravelDocumentStore.countriesIn(sent['countries'])));
      case 'uses':
        return {
          'uses': [
            for (final use in await documents.usesOf(text('id')))
              {
                'tripId': use.trip.id,
                'title': use.trip.title,
                'countries': use.document.countries,
                'isForWholeTrip': use.document.isForWholeTrip,
              },
          ],
        };
      case 'move':
        return made(await documents.moveAttachment(
          text('tripId'),
          targetType: text('targetType'),
          targetId: text('targetId'),
          attachment: text('attachment'),
          kind: kind(),
          travelerId: sent['travelerId'] as String?,
          fields: fields,
        ));
      case 'acknowledge':
        await documents.acknowledge(text('tripId'));
      case 'tidy':
        await documents.tidy(text('tripId'));
      case 'removeAccount':
        await documents.removeAccount();
      default:
        throw const ToolProblem('Unknown action.');
    }
    return const {};
  }

  static Future<void> _answer(
      HttpRequest request, int status, Map<String, Object?> body) async {
    try {
      // Whoever is still sending does not see an answer
      await request.drain<void>();
    } catch (_) {
      // It was read already
    }
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
      ..write(jsonEncode(body));
    await request.response.close();
  }
}
