import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../models/models.dart';

/// The database did not answer. Not the same as "there is nothing".
class StoreUnavailable implements Exception {}

/// Stored as a time of the database, which its automatic deletion needs.
class FirestoreTime {
  final DateTime time;
  const FirestoreTime(this.time);
}

/// One of several changes that are saved together, or none of them
class StoreWrite {
  final String path;
  final Map<String, Object?>? _data;
  final bool _onlyFields;

  /// The version it must still have. Without one, it must exist for
  /// [StoreWrite.update] and must not for [StoreWrite.create].
  final String? version;
  final bool? _exists;

  const StoreWrite.create(this.path, Map<String, Object?> this._data)
      : _onlyFields = false,
        version = null,
        _exists = false;

  /// Replaces the document, or makes a new one
  const StoreWrite.set(this.path, Map<String, Object?> this._data)
      : _onlyFields = false,
        version = null,
        _exists = null;

  /// Changes only the fields in the data. A field that is null is removed.
  const StoreWrite.update(this.path, Map<String, Object?> this._data,
      {this.version})
      : _onlyFields = true,
        _exists = version == null ? true : null;

  const StoreWrite.delete(this.path, {this.version})
      : _data = null,
        _onlyFields = false,
        _exists = null;

  Map<String, Object?> _toMap(String Function(String path) nameOf) => {
        if (_data == null)
          'delete': nameOf(path)
        else
          'update': {
            'name': nameOf(path),
            'fields': FirestoreRestClient.encodeFields(withoutNulls(_data)),
          },
        if (_onlyFields) 'updateMask': {'fieldPaths': _data!.keys.toList()},
        if (version != null)
          'currentDocument': {'updateTime': version}
        else if (_exists != null)
          'currentDocument': {'exists': _exists},
      };

  /// What the document holds afterwards, for tests without a database
  Map<String, Object?>? appliedTo(Map<String, Object?>? before) =>
      _data == null
          ? null
          : withoutNulls({if (_onlyFields) ...?before, ..._data});

  bool fits(String? currentVersion) => version != null
      ? version == currentVersion
      : _exists == null || _exists == (currentVersion != null);

  /// The app stores no nulls either
  static Map<String, Object?> withoutNulls(Map<String, Object?> map) => {
        for (final MapEntry(:key, :value) in map.entries)
          if (value != null)
            key: value is Map<String, Object?> ? withoutNulls(value) : value,
      };
}

/// Lightweight Firestore REST API client for Cloud Run & MCP server.
/// Uses dart:io HttpClient (no heavy SDK dependencies).
class FirestoreRestClient {
  final String projectId;
  String? _explicitToken;

  String? _cachedMetadataToken;
  DateTime? _tokenExpiry;

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 4);

  FirestoreRestClient({
    this.projectId = 'trippy-prod-4524f',
    String? initialToken,
  }) : _explicitToken = initialToken;

  void setToken(String? token) {
    if (token != null && token.isNotEmpty) {
      if (token.startsWith('trippy_pat_')) {
        // PATs are application-layer secrets for MCP clients, not Google Cloud OAuth/ID tokens
        return;
      }
      _explicitToken = token;
    } else {
      _explicitToken = null;
    }
  }

  /// The emulator while testing, the real database otherwise
  static final _database =
      switch (Platform.environment['FIRESTORE_EMULATOR_HOST']) {
        final host? when host.isNotEmpty => 'http://$host',
        _ => 'https://firestore.googleapis.com',
      };

  static final _isIdentityEmulated =
      (Platform.environment['FIREBASE_AUTH_EMULATOR_HOST'] ?? '').isNotEmpty;

  /// Checks who is signed in. The emulator while testing.
  static final _identity =
      switch (Platform.environment['FIREBASE_AUTH_EMULATOR_HOST']) {
        final host? when host.isNotEmpty =>
          'http://$host/identitytoolkit.googleapis.com',
        _ => 'https://identitytoolkit.googleapis.com',
      };

  String get _baseUrl =>
      '$_database/v1/projects/$projectId/databases/(default)/documents';

  /// Resolves an OAuth2 access token via explicit token, env var, or GCP metadata server.
  Future<String?> _resolveToken() async {
    if (_explicitToken != null &&
        _explicitToken!.isNotEmpty &&
        !_explicitToken!.startsWith('trippy_pat_')) {
      return _explicitToken;
    }

    final envToken = Platform.environment['TRIPPY_AUTH_TOKEN'];
    if (envToken != null && envToken.isNotEmpty) {
      return envToken;
    }

    // Check cached metadata token
    if (_cachedMetadataToken != null &&
        _tokenExpiry != null &&
        DateTime.now().isBefore(_tokenExpiry!)) {
      return _cachedMetadataToken;
    }

    // Try Google Cloud metadata server (available in Cloud Run)
    try {
      final uri = Uri.parse(
        'http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token',
      );
      final req = await _client.getUrl(uri).timeout(const Duration(seconds: 2));
      req.headers.set('Metadata-Flavor', 'Google');
      final resp = await req.close().timeout(const Duration(seconds: 2));
      if (resp.statusCode == HttpStatus.ok) {
        final body = await resp.transform(utf8.decoder).join();
        final json = jsonDecode(body) as Map<String, dynamic>;
        final token = json['access_token'] as String?;
        final expiresIn = json['expires_in'] as int? ?? 3600;
        if (token != null) {
          _cachedMetadataToken = token;
          _tokenExpiry = DateTime.now().add(
            Duration(seconds: (expiresIn - 60).clamp(60, 3600)),
          );
          return token;
        }
      }
    } catch (_) {
      // Not running on GCP or metadata server unreachable
    }

    return null;
  }

  /// Convert Dart map to Firestore REST fields map
  static Map<String, dynamic> encodeFields(Map<String, dynamic> data) {
    final fields = <String, dynamic>{};
    for (final entry in data.entries) {
      final encoded = _encodeValue(entry.value);
      if (encoded != null) {
        fields[entry.key] = encoded;
      }
    }
    return fields;
  }

  static dynamic _encodeValue(dynamic value) {
    if (value == null) return {'nullValue': null};
    if (value is bool) return {'booleanValue': value};
    if (value is int) return {'integerValue': value.toString()};
    if (value is double) return {'doubleValue': value};
    if (value is String) return {'stringValue': value};
    if (value is FirestoreTime) {
      return {'timestampValue': value.time.toUtc().toIso8601String()};
    }
    if (value is DateTime) return {'stringValue': value.toIso8601String()};
    if (value is List) {
      return {
        'arrayValue': {
          'values': value.map(_encodeValue).where((v) => v != null).toList(),
        },
      };
    }
    if (value is Map) {
      final mapFields = <String, dynamic>{};
      for (final k in value.keys) {
        final enc = _encodeValue(value[k]);
        if (enc != null) mapFields[k.toString()] = enc;
      }
      return {
        'mapValue': {'fields': mapFields},
      };
    }
    return {'stringValue': value.toString()};
  }

  /// Decode Firestore REST fields into normal Dart map
  static Map<String, dynamic> decodeFields(Map<String, dynamic>? fields) {
    if (fields == null) return {};
    final result = <String, dynamic>{};
    for (final entry in fields.entries) {
      result[entry.key] = _decodeValue(entry.value);
    }
    return result;
  }

  static dynamic _decodeValue(dynamic raw) {
    if (raw is! Map) return raw;
    if (raw.containsKey('nullValue')) return null;
    if (raw.containsKey('stringValue')) return raw['stringValue'];
    if (raw.containsKey('booleanValue')) return raw['booleanValue'];
    if (raw.containsKey('integerValue')) {
      return int.tryParse(raw['integerValue'].toString()) ?? 0;
    }
    if (raw.containsKey('doubleValue')) {
      final v = raw['doubleValue'];
      return v is num ? v.toDouble() : double.tryParse(v.toString()) ?? 0.0;
    }
    if (raw.containsKey('timestampValue')) return raw['timestampValue'];
    if (raw.containsKey('arrayValue')) {
      final list = raw['arrayValue']?['values'] as List<dynamic>?;
      return list?.map(_decodeValue).toList() ?? [];
    }
    if (raw.containsKey('mapValue')) {
      final f = raw['mapValue']?['fields'] as Map<String, dynamic>?;
      return decodeFields(f);
    }
    return raw;
  }

  // ---------- Single documents, for the sign-in of assistants

  /// Sends a request about one document. Returns the status and the answer,
  /// or throws [StoreUnavailable] unless the status says something about it.
  Future<({int status, Map<String, dynamic> body})> _ask(
    String method,
    String url, [
    Map<String, Object?>? sent,
  ]) async {
    final token = await _resolveToken();
    try {
      if (token == null) throw StoreUnavailable();
      final req = await _client.openUrl(method, Uri.parse(url));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (sent != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(sent));
      }
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final body = await resp.transform(utf8.decoder).join();
      // Not found, or it is not as it was expected to be
      const says = {200, 400, 404, 409, 412};
      if (!says.contains(resp.statusCode)) throw StoreUnavailable();
      return (
        status: resp.statusCode,
        body: jsonDecode(body) as Map<String, dynamic>,
      );
    } catch (e) {
      stderr.writeln('FirestoreRestClient: No answer: ${e.runtimeType}');
      throw StoreUnavailable();
    }
  }

  /// Writes if [condition] is met. Conditions only work in a commit: in the
  /// address of a document, the version is ignored.
  Future<bool> _commit(
    Map<String, Object?> write, [
    Map<String, Object?>? condition,
  ]) async {
    final done = await _ask('POST', '$_baseUrl:commit', {
      'writes': [
        {...write, 'currentDocument': ?condition},
      ],
    });
    return done.status == HttpStatus.ok;
  }

  String _name(String path) =>
      'projects/$projectId/databases/(default)/documents/$path';

  /// Null if there is none. [version] tells whether it changed since.
  Future<({Map<String, dynamic> data, String version})?> readDocument(
    String path,
  ) async {
    final found = await _ask('GET', '$_baseUrl/$path');
    if (found.status == HttpStatus.notFound) return null;
    if (found.status != HttpStatus.ok) throw StoreUnavailable();
    return (
      data: decodeFields(found.body['fields'] as Map<String, dynamic>?),
      version: found.body['updateTime'] as String,
    );
  }

  /// When the document was first saved. Null if there is none.
  Future<DateTime?> documentCreatedAt(String path) async {
    final found = await _ask('GET', '$_baseUrl/$path');
    if (found.status == HttpStatus.notFound) return null;
    if (found.status != HttpStatus.ok) throw StoreUnavailable();
    return DateTime.parse(found.body['createTime'] as String);
  }

  Future<void> createDocument(String path, Map<String, Object?> data) async {
    final done = await _commit(
      {
        'update': {'name': _name(path), 'fields': encodeFields(data)},
      },
      const {'exists': false},
    );
    if (!done) throw StoreUnavailable();
  }

  /// Changes only the fields in [data]. Returns false, without changing
  /// anything, if the document is gone or has another version.
  Future<bool> updateDocument(
    String path,
    Map<String, Object?> data, {
    String? ifUnchangedSince,
  }) => _commit(
    {
      'update': {'name': _name(path), 'fields': encodeFields(data)},
      'updateMask': {'fieldPaths': data.keys.toList()},
    },
    {
      if (ifUnchangedSince == null)
        'exists': true
      else
        'updateTime': ifUnchangedSince,
    },
  );

  /// Saves all [writes] or none. False if one of the documents is not as its
  /// write expects, so that the caller can read them again.
  Future<bool> commitAll(List<StoreWrite> writes) async {
    final done = await _ask('POST', '$_baseUrl:commit', {
      'writes': [for (final w in writes) w._toMap(_name)],
    });
    return done.status == HttpStatus.ok;
  }

  /// All documents directly in [collection], such as `trips/t1/flights`
  Future<List<({String path, Map<String, dynamic> data, String version})>>
      listDocuments(String collection) async {
    final found = <({String path, Map<String, dynamic> data, String version})>[];
    String? next;
    do {
      final page = await _ask(
          'GET',
          '${Uri.parse('$_baseUrl/$collection').replace(queryParameters: {
                'pageSize': '300',
                'pageToken': ?next,
              })}');
      if (page.status != HttpStatus.ok) throw StoreUnavailable();
      for (final doc in page.body['documents'] as List<dynamic>? ?? const []) {
        final name = (doc as Map<String, dynamic>)['name'] as String;
        found.add((
          path: name.substring(_name('').length),
          data: decodeFields(doc['fields'] as Map<String, dynamic>?),
          version: doc['updateTime'] as String,
        ));
      }
      next = page.body['nextPageToken'] as String?;
    } while (next != null && next.isNotEmpty);
    return found;
  }

  Future<void> deleteDocument(String path) async {
    if (!await _commit({'delete': _name(path)})) throw StoreUnavailable();
  }

  // ---------- Files

  static final _storage =
      switch (Platform.environment['FIREBASE_STORAGE_EMULATOR_HOST']) {
        final host? when host.isNotEmpty => 'http://$host',
        _ => 'https://storage.googleapis.com',
      };

  String get _bucket =>
      Platform.environment['TRIPPY_STORAGE_BUCKET'] ??
      '$projectId.firebasestorage.app';

  /// Stores a new file for [owner] and returns the address that opens it, like
  /// the one the app gets for its uploads. Null if it could not be stored.
  Future<String?> storeFile(
    String path,
    List<int> bytes, {
    required String mimeType,
    required String owner,
  }) async {
    final token = await _resolveToken();
    if (token == null) return null;
    final random = Random.secure();
    String randomText() => [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    // Firebase opens a file for whoever has the token kept with it
    final fileToken = randomText();
    final boundary = 'trippy-${randomText()}';
    final about = jsonEncode({
      'name': path,
      'contentType': mimeType,
      'metadata': {'firebaseStorageDownloadTokens': fileToken, 'owner': owner},
    });
    try {
      final req = await _client.postUrl(
        Uri.parse('$_storage/upload/storage/v1/b/$_bucket/o').replace(
          queryParameters: {
            'uploadType': 'multipart',
            // Never replaces a file
            'ifGenerationMatch': '0',
          },
        ),
      );
      req.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..set(
          HttpHeaders.contentTypeHeader,
          'multipart/related; boundary=$boundary',
        );
      req
        ..add(
          utf8.encode(
            '--$boundary\r\nContent-Type: application/json; charset=UTF-8'
            '\r\n\r\n$about\r\n--$boundary\r\nContent-Type: $mimeType'
            '\r\n\r\n',
          ),
        )
        ..add(bytes)
        ..add(utf8.encode('\r\n--$boundary--\r\n'));
      final resp = await req.close().timeout(const Duration(seconds: 60));
      await resp.drain<void>();
      if (resp.statusCode != HttpStatus.ok) {
        stderr.writeln('A file was not stored (${resp.statusCode})');
        return null;
      }
      final host = _storage.startsWith('http://')
          ? _storage
          : 'https://firebasestorage.googleapis.com';
      return '$host/v0/b/$_bucket/o/${Uri.encodeComponent(path)}'
          '?alt=media&token=$fileToken';
    } catch (e) {
      stderr.writeln('A file was not stored: ${e.runtimeType}');
      return null;
    }
  }

  /// Stores a file that has no link: only this server can read it. False if it
  /// could not be stored.
  Future<bool> storePrivateFile(
    String path,
    List<int> bytes, {
    required String mimeType,
  }) async {
    final token = await _resolveToken();
    if (token == null) return false;
    try {
      final req = await _client.postUrl(
        Uri.parse('$_storage/upload/storage/v1/b/$_bucket/o').replace(
          queryParameters: {
            'uploadType': 'media',
            'name': path,
            'ifGenerationMatch': '0',
          },
        ),
      );
      req.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..set(HttpHeaders.contentTypeHeader, mimeType);
      req.add(bytes);
      final resp = await req.close().timeout(const Duration(seconds: 60));
      await resp.drain<void>();
      if (resp.statusCode == HttpStatus.ok) return true;
      stderr.writeln('A file was not stored (${resp.statusCode})');
    } catch (e) {
      stderr.writeln('A file was not stored: ${e.runtimeType}');
    }
    return false;
  }

  /// Null if there is none, or it could not be read.
  Future<Uint8List?> readStoredFile(String path) async {
    final token = await _resolveToken();
    if (token == null) return null;
    try {
      final req = await _client.getUrl(
        Uri.parse(
          '$_storage/storage/v1/b/$_bucket/o/${Uri.encodeComponent(path)}'
          '?alt=media',
        ),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        return null;
      }
      final bytes = BytesBuilder(copy: false);
      await resp.forEach(bytes.add);
      return bytes.takeBytes();
    } catch (e) {
      stderr.writeln('A file could not be read: ${e.runtimeType}');
      return null;
    }
  }

  /// Where the file behind a link of [storeFile] or of the app is stored. Null
  /// for links to anywhere else.
  String? storedPathOf(String link) {
    final uri = Uri.tryParse(link.trim());
    if (uri == null) return null;
    final parts = uri.pathSegments;
    return parts.length == 5 &&
            parts[0] == 'v0' &&
            parts[1] == 'b' &&
            parts[2] == _bucket &&
            parts[3] == 'o'
        ? parts[4]
        : null;
  }

  /// Removes a file. False if it may still be there.
  Future<bool> removeFile(String path) async {
    final token = await _resolveToken();
    if (token == null) return false;
    try {
      final req = await _client.deleteUrl(
        Uri.parse(
          '$_storage/storage/v1/b/$_bucket/o/${Uri.encodeComponent(path)}',
        ),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close().timeout(const Duration(seconds: 20));
      await resp.drain<void>();
      return resp.statusCode < 300 || resp.statusCode == HttpStatus.notFound;
    } catch (e) {
      stderr.writeln('A file was not removed: ${e.runtimeType}');
      return false;
    }
  }

  /// The documents of [collection] whose list [field] holds [value], with
  /// their paths and versions
  Future<List<({String path, Map<String, dynamic> data, String version})>>
  findDocuments(String collection, String field, String value) async {
    final token = await _resolveToken();
    try {
      if (token == null) throw StoreUnavailable();
      final req = await _client.postUrl(Uri.parse('$_baseUrl:runQuery'));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'structuredQuery': {
            'from': [
              {'collectionId': collection},
            ],
            'where': {
              'fieldFilter': {
                'field': {'fieldPath': field},
                'op': 'ARRAY_CONTAINS',
                'value': {'stringValue': value},
              },
            },
          },
        }),
      );
      final resp = await req.close().timeout(const Duration(seconds: 20));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != HttpStatus.ok) throw StoreUnavailable();
      final prefix = _name('');
      return [
        for (final row in jsonDecode(body) as List<dynamic>)
          if ((row as Map<String, dynamic>)['document']
              case final Map<String, dynamic> doc)
            (
              path: (doc['name'] as String).substring(prefix.length),
              data: decodeFields(doc['fields'] as Map<String, dynamic>?),
              version: doc['updateTime'] as String,
            ),
      ];
    } catch (e) {
      stderr.writeln('FirestoreRestClient: No answer: ${e.runtimeType}');
      throw StoreUnavailable();
    }
  }

  /// Fetch all trips in the Firestore database
  Future<List<Trip>?> getTrips() async {
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      final trips = <Trip>[];
      String? next;
      do {
        final uri = Uri.parse('$_baseUrl/trips')
            .replace(queryParameters: {'pageSize': '300', 'pageToken': ?next});
        final req = await _client.getUrl(uri);
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        final resp = await req.close();
        if (resp.statusCode != HttpStatus.ok) {
          await resp.drain<void>();
          return null;
        }

        final body = await resp.transform(utf8.decoder).join();
        final json = jsonDecode(body) as Map<String, dynamic>;
        for (final doc in json['documents'] as List<dynamic>? ?? []) {
          final docMap = doc as Map<String, dynamic>;
          final fields = docMap['fields'] as Map<String, dynamic>?;
          if (fields != null) {
            final decoded = decodeFields(fields);
            // Set ID from document path if missing
            final name = docMap['name'] as String? ?? '';
            final docId = name.split('/').last;
            if (decoded['id'] == null || (decoded['id'] as String).isEmpty) {
              decoded['id'] = docId;
            }
            trips.add(Trip.fromMap(decoded));
          }
        }
        next = json['nextPageToken'] as String?;
      } while (next != null && next.isNotEmpty);
      return trips;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error fetching trips: ${e.runtimeType}',
      );
      return null;
    }
  }

  /// Fetch activities for a trip
  Future<List<Activity>?> getActivities(String tripId) async {
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      final uri = Uri.parse('$_baseUrl/trips/$tripId/activities?pageSize=300');
      final req = await _client.getUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) return null;

      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final docs = json['documents'] as List<dynamic>? ?? [];

      final activities = <Activity>[];
      for (final doc in docs) {
        final docMap = doc as Map<String, dynamic>;
        final fields = docMap['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          final decoded = decodeFields(fields);
          final name = docMap['name'] as String? ?? '';
          final docId = name.split('/').last;
          if (decoded['id'] == null || (decoded['id'] as String).isEmpty) {
            decoded['id'] = docId;
          }
          decoded['tripId'] = tripId;
          activities.add(Activity.fromMap(decoded));
        }
      }
      return activities;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error fetching activities for $tripId: $e',
      );
      return null;
    }
  }

  /// Fetch stays for a trip
  Future<List<Stay>?> getStays(String tripId) async {
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      final uri = Uri.parse('$_baseUrl/trips/$tripId/stays?pageSize=100');
      final req = await _client.getUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) return null;

      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final docs = json['documents'] as List<dynamic>? ?? [];

      final stays = <Stay>[];
      for (final doc in docs) {
        final docMap = doc as Map<String, dynamic>;
        final fields = docMap['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          final decoded = decodeFields(fields);
          final name = docMap['name'] as String? ?? '';
          final docId = name.split('/').last;
          if (decoded['id'] == null || (decoded['id'] as String).isEmpty) {
            decoded['id'] = docId;
          }
          decoded['tripId'] = tripId;
          stays.add(Stay.fromMap(decoded));
        }
      }
      return stays;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error fetching stays for $tripId: $e',
      );
      return null;
    }
  }

  /// Fetch flights for a trip
  Future<List<Flight>?> getFlights(String tripId) async {
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      final uri = Uri.parse('$_baseUrl/trips/$tripId/flights?pageSize=100');
      final req = await _client.getUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) return null;

      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final docs = json['documents'] as List<dynamic>? ?? [];

      final flights = <Flight>[];
      for (final doc in docs) {
        final docMap = doc as Map<String, dynamic>;
        final fields = docMap['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          final decoded = decodeFields(fields);
          final name = docMap['name'] as String? ?? '';
          final docId = name.split('/').last;
          if (decoded['id'] == null || (decoded['id'] as String).isEmpty) {
            decoded['id'] = docId;
          }
          decoded['tripId'] = tripId;
          flights.add(Flight.fromMap(decoded));
        }
      }
      return flights;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error fetching flights for $tripId: $e',
      );
      return null;
    }
  }

  /// Save or update an activity directly in Firestore
  Future<bool> saveActivity(Activity act) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse(
        '$_baseUrl/trips/${act.tripId}/activities/${act.id}',
      );
      final req = await _client.patchUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;

      final map = act.toMap();
      final payload = jsonEncode({'fields': encodeFields(map)});
      req.write(payload);

      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        stderr.writeln(
          'FirestoreRestClient: Error saving activity ${act.id} (${resp.statusCode})',
        );
        return false;
      }
      return true;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error saving activity ${act.id}: $e',
      );
      return false;
    }
  }

  /// Delete an activity in Firestore
  Future<bool> deleteActivity(String tripId, String activityId) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse('$_baseUrl/trips/$tripId/activities/$activityId');
      final req = await _client.deleteUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      return resp.statusCode == HttpStatus.ok;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error deleting activity $activityId: $e',
      );
      return false;
    }
  }

  /// Save or update a stay in Firestore
  Future<bool> saveStay(Stay stay) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse('$_baseUrl/trips/${stay.tripId}/stays/${stay.id}');
      final req = await _client.patchUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;

      final map = stay.toMap();
      final payload = jsonEncode({'fields': encodeFields(map)});
      req.write(payload);

      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        stderr.writeln(
          'FirestoreRestClient: Error saving stay ${stay.id} (${resp.statusCode})',
        );
        return false;
      }
      return true;
    } catch (e) {
      stderr.writeln('FirestoreRestClient: Error saving stay ${stay.id}: $e');
      return false;
    }
  }

  /// Delete a stay in Firestore
  Future<bool> deleteStay(String tripId, String stayId) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse('$_baseUrl/trips/$tripId/stays/$stayId');
      final req = await _client.deleteUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      return resp.statusCode == HttpStatus.ok;
    } catch (e) {
      stderr.writeln('FirestoreRestClient: Error deleting stay $stayId: $e');
      return false;
    }
  }

  /// Save or update a flight in Firestore
  Future<bool> saveFlight(Flight flight) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse(
        '$_baseUrl/trips/${flight.tripId}/flights/${flight.id}',
      );
      final req = await _client.patchUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;

      final map = flight.toMap();
      final payload = jsonEncode({'fields': encodeFields(map)});
      req.write(payload);

      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        stderr.writeln(
          'FirestoreRestClient: Error saving flight ${flight.id} (${resp.statusCode})',
        );
        return false;
      }
      return true;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error saving flight ${flight.id}: $e',
      );
      return false;
    }
  }

  /// Delete a flight in Firestore
  Future<bool> deleteFlight(String tripId, String flightId) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse('$_baseUrl/trips/$tripId/flights/$flightId');
      final req = await _client.deleteUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      return resp.statusCode == HttpStatus.ok;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error deleting flight $flightId: $e',
      );
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Group Trip Items (/trip_groups/{groupId}/{activities|stays|flights})
  // ---------------------------------------------------------------------------

  /// Fetch a Group Trip. `found` is false when Firestore says it does not exist;
  /// the result is null when that could not be determined (offline, denied).
  Future<({bool found, TripGroup? group})?> getTripGroup(String groupId) async {
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      final uri = Uri.parse('$_baseUrl/trip_groups/$groupId');
      final req = await _client.getUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode == HttpStatus.notFound) {
        return (found: false, group: null);
      }
      if (resp.statusCode != HttpStatus.ok) return null;

      final fields = (jsonDecode(body) as Map<String, dynamic>)['fields'];
      if (fields is! Map<String, dynamic>) return null;
      final decoded = decodeFields(fields);
      decoded['id'] ??= groupId;
      return (found: true, group: TripGroup.fromMap(decoded));
    } catch (e) {
      stderr.writeln('FirestoreRestClient: Error fetching group $groupId: $e');
      return null;
    }
  }

  /// Fetch shared Group Activities for a Group Trip
  Future<List<Activity>?> getGroupActivities(String groupId) async {
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      final uri = Uri.parse(
        '$_baseUrl/trip_groups/$groupId/activities?pageSize=300',
      );
      final req = await _client.getUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) return null;

      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final docs = json['documents'] as List<dynamic>? ?? [];

      final activities = <Activity>[];
      for (final doc in docs) {
        final docMap = doc as Map<String, dynamic>;
        final fields = docMap['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          final decoded = decodeFields(fields);
          final name = docMap['name'] as String? ?? '';
          final docId = name.split('/').last;
          if (decoded['id'] == null || (decoded['id'] as String).isEmpty) {
            decoded['id'] = docId;
          }
          decoded['groupId'] ??= groupId;
          decoded['tripId'] ??= decoded['ownerTripId'] ?? '';
          activities.add(Activity.fromMap(decoded));
        }
      }
      return activities;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error fetching group activities for $groupId: $e',
      );
      return null;
    }
  }

  /// Linked photo albums of a trip, or of a group when [groupId] is set.
  Future<List<PhotoAlbum>?> getPhotoAlbums({
    String? tripId,
    String? groupId,
  }) async {
    final token = await _resolveToken();
    if (token == null) return null;
    final parent = groupId != null ? 'trip_groups/$groupId' : 'trips/$tripId';

    try {
      final uri = Uri.parse('$_baseUrl/$parent/photo_albums?pageSize=100');
      final req = await _client.getUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != HttpStatus.ok) return null;

      final json = jsonDecode(body) as Map<String, dynamic>;
      return [
        for (final doc in json['documents'] as List<dynamic>? ?? const [])
          if ((doc as Map<String, dynamic>)['fields']
              case final Map<String, dynamic> fields)
            PhotoAlbum.fromMap(decodeFields(fields), groupId: groupId),
      ];
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error fetching albums of $parent: $e',
      );
      return null;
    }
  }

  /// Fetch shared Group Stays for a Group Trip
  Future<List<Stay>?> getGroupStays(String groupId) async {
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      final uri = Uri.parse(
        '$_baseUrl/trip_groups/$groupId/stays?pageSize=100',
      );
      final req = await _client.getUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) return null;

      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final docs = json['documents'] as List<dynamic>? ?? [];

      final stays = <Stay>[];
      for (final doc in docs) {
        final docMap = doc as Map<String, dynamic>;
        final fields = docMap['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          final decoded = decodeFields(fields);
          final name = docMap['name'] as String? ?? '';
          final docId = name.split('/').last;
          if (decoded['id'] == null || (decoded['id'] as String).isEmpty) {
            decoded['id'] = docId;
          }
          decoded['groupId'] ??= groupId;
          decoded['tripId'] ??= decoded['ownerTripId'] ?? '';
          stays.add(Stay.fromMap(decoded));
        }
      }
      return stays;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error fetching group stays for $groupId: $e',
      );
      return null;
    }
  }

  /// Fetch shared Group Flights for a Group Trip
  Future<List<Flight>?> getGroupFlights(String groupId) async {
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      final uri = Uri.parse(
        '$_baseUrl/trip_groups/$groupId/flights?pageSize=100',
      );
      final req = await _client.getUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) return null;

      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final docs = json['documents'] as List<dynamic>? ?? [];

      final flights = <Flight>[];
      for (final doc in docs) {
        final docMap = doc as Map<String, dynamic>;
        final fields = docMap['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          final decoded = decodeFields(fields);
          final name = docMap['name'] as String? ?? '';
          final docId = name.split('/').last;
          if (decoded['id'] == null || (decoded['id'] as String).isEmpty) {
            decoded['id'] = docId;
          }
          decoded['groupId'] ??= groupId;
          decoded['tripId'] ??= decoded['ownerTripId'] ?? '';
          flights.add(Flight.fromMap(decoded));
        }
      }
      return flights;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error fetching group flights for $groupId: $e',
      );
      return null;
    }
  }

  /// Save or update a Group Activity in Firestore
  Future<bool> saveGroupActivity(String groupId, Activity act) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse(
        '$_baseUrl/trip_groups/$groupId/activities/${act.id}',
      );
      final req = await _client.patchUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;

      final map = act.toMap();
      final payload = jsonEncode({'fields': encodeFields(map)});
      req.write(payload);

      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        stderr.writeln(
          'FirestoreRestClient: Error saving group activity ${act.id} (${resp.statusCode})',
        );
        return false;
      }
      return true;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error saving group activity ${act.id}: $e',
      );
      return false;
    }
  }

  /// Delete a Group Activity in Firestore
  Future<bool> deleteGroupActivity(String groupId, String activityId) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse(
        '$_baseUrl/trip_groups/$groupId/activities/$activityId',
      );
      final req = await _client.deleteUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      return resp.statusCode == HttpStatus.ok;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error deleting group activity $activityId: $e',
      );
      return false;
    }
  }

  /// Save or update a Group Stay in Firestore
  Future<bool> saveGroupStay(String groupId, Stay stay) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse('$_baseUrl/trip_groups/$groupId/stays/${stay.id}');
      final req = await _client.patchUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;

      final map = stay.toMap();
      final payload = jsonEncode({'fields': encodeFields(map)});
      req.write(payload);

      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        stderr.writeln(
          'FirestoreRestClient: Error saving group stay ${stay.id} (${resp.statusCode})',
        );
        return false;
      }
      return true;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error saving group stay ${stay.id}: $e',
      );
      return false;
    }
  }

  /// Delete a Group Stay in Firestore
  Future<bool> deleteGroupStay(String groupId, String stayId) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse('$_baseUrl/trip_groups/$groupId/stays/$stayId');
      final req = await _client.deleteUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      return resp.statusCode == HttpStatus.ok;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error deleting group stay $stayId: $e',
      );
      return false;
    }
  }

  /// Save or update a Group Flight in Firestore
  Future<bool> saveGroupFlight(String groupId, Flight flight) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse(
        '$_baseUrl/trip_groups/$groupId/flights/${flight.id}',
      );
      final req = await _client.patchUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;

      final map = flight.toMap();
      final payload = jsonEncode({'fields': encodeFields(map)});
      req.write(payload);

      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        stderr.writeln(
          'FirestoreRestClient: Error saving group flight ${flight.id} (${resp.statusCode})',
        );
        return false;
      }
      return true;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error saving group flight ${flight.id}: $e',
      );
      return false;
    }
  }

  /// Delete a Group Flight in Firestore
  Future<bool> deleteGroupFlight(String groupId, String flightId) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse('$_baseUrl/trip_groups/$groupId/flights/$flightId');
      final req = await _client.deleteUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      return resp.statusCode == HttpStatus.ok;
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error deleting group flight $flightId: $e',
      );
      return false;
    }
  }

  /// What only the app changes. This server may hold an older copy of a trip,
  /// which must not bring back a replaced code or drop somebody who just joined.
  static const _appManagedTripFields = {
    'ownerId',
    'members',
    'memberIds',
    'inviteCode',
    'defaultInviteRole',
    'groupId',
    'groupPartyName',
    'groupPartyColor',
    'groupDefaultVisibility',
    'groupMemberUserIds',
    'isCoordinated',
    'coordinatorIds',
    'travelers',
    'travelerUserIds',
    'journeyNotNeeded',
    'createdAt',
  };

  Future<bool> createTrip(Trip trip) => _saveDocument('trips/${trip.id}', {
    ...trip.toMap(),
    'memberIds': <String>{trip.ownerId, ...trip.members.keys}.toList(),
  });

  /// Update trip in Firestore (e.g. dayLocations, metadata)
  Future<bool> saveTrip(Trip trip) async {
    final saved = await _saveDocument(
      'trips/${trip.id}',
      trip.toMap()..removeWhere((k, _) => _appManagedTripFields.contains(k)),
      keepOtherFields: true,
    );
    if (saved && trip.isInGroup) {
      try {
        await describeTripInGroup(trip.id);
      } on StoreUnavailable {
        // The trip is saved. The group gets it with the next change.
      }
    }
    return saved;
  }

  /// Tells the group of a trip what its members may know about it, as both are
  /// now. They cannot read the trip itself. False if there was nothing to do.
  Future<bool> describeTripInGroup(String tripId) async {
    for (var tries = 0; tries < 5; tries++) {
      final trip = (await readDocument('trips/$tripId'))?.data;
      final groupId = trip?['groupId'];
      if (trip == null || groupId is! String || groupId.isEmpty) return false;
      final path = 'trip_groups/$groupId';
      final group = await readDocument(path);
      final parties = group?.data['partyTrips'];
      final party = parties is Map ? parties[tripId] : null;
      if (group == null || party is! Map) return false;
      final now = {
        'tripTitle': trip['title'],
        'tripStartDate': trip['startDate'],
        'tripEndDate': trip['endDate'],
        'tripOwnerId': trip['ownerId'],
      };
      if (now.entries.every((e) => party[e.key] == e.value)) return false;
      if (await updateDocument(path, {
        'partyTrips': {
          ...parties as Map<String, dynamic>,
          tripId: {...party, ...now},
        },
      }, ifUnchangedSince: group.version)) {
        return true;
      }
    }
    throw StoreUnavailable();
  }

  /// Makes the code of [trip] work for joining, like the app does.
  Future<bool> saveTripInvite(Trip trip) {
    final code = trip.inviteCode.trim().toUpperCase();
    return _saveDocument('trip_invites/$code', {
      'inviteCode': code,
      'tripId': trip.id,
      'defaultInviteRole': trip.defaultInviteRole.name,
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  Future<bool> _saveDocument(
    String path,
    Map<String, dynamic> map, {
    bool keepOtherFields = false,
  }) async {
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse('$_baseUrl/$path').replace(
        queryParameters: keepOtherFields
            ? {
                'updateMask.fieldPaths': map.keys.toList(),
                'currentDocument.exists': 'true',
              }
            : null,
      );
      final req = await _client.patchUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;

      final payload = jsonEncode({'fields': encodeFields(map)});
      req.write(payload);

      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        stderr.writeln(
          'FirestoreRestClient: Error saving $path (${resp.statusCode})',
        );
        return false;
      }
      return true;
    } catch (e) {
      stderr.writeln('FirestoreRestClient: Error saving $path: $e');
      return false;
    }
  }

  /// Look up a user's Firebase UID by their email using Google Identity Toolkit API.
  Future<String?> lookupUidByEmail(String email) async {
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      final uri = Uri.parse(
        '$_identity/v1/projects/$projectId/accounts:lookup',
      );
      final req = await _client.postUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.set('X-Goog-User-Project', projectId);
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'email': [email.trim().toLowerCase()],
        }),
      );

      final resp = await req.close();
      if (resp.statusCode == HttpStatus.ok) {
        final body = await resp.transform(utf8.decoder).join();
        final json = jsonDecode(body) as Map<String, dynamic>;
        final users = json['users'] as List<dynamic>?;
        if (users != null && users.isNotEmpty) {
          final localId = users.first['localId'] as String?;
          if (localId != null && localId.isNotEmpty) {
            return localId;
          }
        }
      }
    } catch (e) {
      stderr.writeln(
        'FirestoreRestClient: Error looking up a user ID: ${e.runtimeType}',
      );
    }
    return null;
  }

  /// The account of a user, or null if it could not be read. A guest has none
  /// that they could sign in to again.
  Future<({String? name, bool isGuest})?> accountOf(String userId) async {
    final token = await _resolveToken();
    if (token == null) return null;
    try {
      final req = await _client.postUrl(Uri.parse(
        '$_identity/v1/projects/$projectId/accounts:lookup',
      ));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.set('X-Goog-User-Project', projectId);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'localId': [userId],
      }));
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != HttpStatus.ok) return null;
      final users = (jsonDecode(body) as Map<String, dynamic>)['users'];
      if (users is! List || users.isEmpty) return null;
      final user = users.first as Map<String, dynamic>;
      final name = '${user['displayName'] ?? ''}'.trim();
      return (
        name: name.isEmpty ? null : name,
        isGuest: (user['providerUserInfo'] as List? ?? const []).isEmpty &&
            user['email'] == null,
      );
    } catch (e) {
      stderr.writeln('FirestoreRestClient: No account: ${e.runtimeType}');
      return null;
    }
  }

  /// Cryptographically verify a Firebase Auth ID Token using Google Identity Toolkit.
  /// Returns a Map with 'uid' and 'email' if valid, or null if invalid or expired.
  Future<Map<String, String>?> verifyIdToken(String idToken) async {
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      // The emulator checks tokens only for requests of apps, with a key
      final uri = Uri.parse(_isIdentityEmulated
          ? '$_identity/v1/accounts:lookup?key=emulator'
          : '$_identity/v1/projects/$projectId/accounts:lookup');
      final req = await _client.postUrl(uri);
      if (!_isIdentityEmulated) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        req.headers.set('X-Goog-User-Project', projectId);
      }
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'idToken': idToken.trim()}));

      final resp = await req.close();
      if (resp.statusCode == HttpStatus.ok) {
        final body = await resp.transform(utf8.decoder).join();
        final json = jsonDecode(body) as Map<String, dynamic>;
        final users = json['users'] as List<dynamic>?;
        if (users != null && users.isNotEmpty) {
          final first = users.first as Map<String, dynamic>;
          final localId = first['localId'] as String?;
          final email = first['email'] as String?;
          // A guest has signed in with nothing
          final providers = first['providerUserInfo'] as List<dynamic>?;
          if (localId != null && localId.isNotEmpty) {
            return {
              'uid': localId,
              'email': ?email,
              if (providers == null || providers.isEmpty) 'guest': 'true',
            };
          }
        }
      }
    } catch (e) {
      stderr.writeln('FirestoreRestClient: Error verifying ID token: $e');
    }
    return null;
  }

  /// Compute SHA-256 hash of a Personal Access Token.
  static String hashPat(String token) {
    return sha256.convert(utf8.encode(token.trim())).toString();
  }

  /// Looks up a Personal Access Token from Firestore `mcp_api_keys/{tokenHash}`.
  /// Returns a map with `userId`, `userEmail`, `name` if valid and enabled, else null.
  Future<Map<String, dynamic>?> lookupPersonalAccessToken(
    String rawToken,
  ) async {
    final clean = rawToken.trim();
    if (clean.isEmpty) return null;
    final tokenHash = hashPat(clean);
    final token = await _resolveToken();
    if (token == null) return null;

    try {
      final uri = Uri.parse('$_baseUrl/mcp_api_keys/$tokenHash');
      final req = await _client.getUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) return null;

      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final fields = json['fields'] as Map<String, dynamic>?;
      if (fields == null) return null;

      final decoded = decodeFields(fields);
      if (decoded['enabled'] == false ||
          !_keyEnd(decoded).isAfter(DateTime.now())) {
        return null;
      }

      final userId = decoded['userId'] as String?;
      final userEmail = decoded['userEmail'] as String?;
      if (userId == null || userId.isEmpty) return null;

      final lastUsed = decoded['lastUsedAt'];
      if (lastUsed == null) {
        // The setup wizard is waiting for this one, and Cloud Run may pause
        // work that is left over after the response.
        await _touchPatLastUsed(tokenHash, token);
      } else if (isLastUsedStale(lastUsed, DateTime.now())) {
        _touchPatLastUsed(tokenHash, token).ignore();
      }

      return {
        'userId': userId,
        'userEmail': userEmail ?? '',
        'name': decoded['name'] as String? ?? 'Personal Access Token',
        'createdAt': decoded['createdAt'],
      };
    } catch (e) {
      stderr.writeln('FirestoreRestClient: Error looking up PAT: $e');
      return null;
    }
  }

  /// Keys from before there was an end date work for 90 days.
  static DateTime _keyEnd(Map<String, dynamic> key) {
    final end = DateTime.tryParse('${key['expiresAt']}');
    if (end != null) return end;
    final created = DateTime.tryParse('${key['createdAt']}');
    return created == null
        ? DateTime.utc(2027, 3, 31)
        : created.add(const Duration(days: 90));
  }

  /// Use is recorded at most every five minutes, to save writes.
  static bool isLastUsedStale(Object lastUsedAt, DateTime now) {
    final at = DateTime.tryParse(lastUsedAt.toString());
    return at == null || now.difference(at) >= const Duration(minutes: 5);
  }

  Future<void> _touchPatLastUsed(String tokenHash, String authToken) async {
    try {
      final uri = Uri.parse(
        '$_baseUrl/mcp_api_keys/$tokenHash?updateMask.fieldPaths=lastUsedAt',
      );
      final req = await _client.patchUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $authToken');
      req.headers.contentType = ContentType.json;
      final payload = {
        'fields': {
          'lastUsedAt': {
            'stringValue': DateTime.now().toUtc().toIso8601String(),
          },
        },
      };
      req.write(jsonEncode(payload));
      final resp = await req.close();
      await resp.drain<void>();
    } catch (e) {
      stderr.writeln('FirestoreRestClient: Error recording token use: $e');
    }
  }

  /// Store or register a Personal Access Token in Firestore `mcp_api_keys/{tokenHash}`.
  Future<bool> registerPersonalAccessToken({
    required String rawToken,
    required String userId,
    required String userEmail,
    String name = 'MCP Access Token',
  }) async {
    final tokenHash = hashPat(rawToken);
    final token = await _resolveToken();
    if (token == null) return false;

    try {
      final uri = Uri.parse('$_baseUrl/mcp_api_keys/$tokenHash');
      final req = await _client.patchUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;
      final prefix = rawToken.length > 15
          ? '${rawToken.substring(0, 14)}...'
          : rawToken;
      final payload = {
        'fields': encodeFields({
          'userId': userId,
          'userEmail': userEmail,
          'name': name,
          'tokenPrefix': prefix,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'lastUsedAt': DateTime.now().toUtc().toIso8601String(),
          'expiresAt': DateTime.now()
              .toUtc()
              .add(const Duration(days: 90))
              .toIso8601String(),
          'enabled': true,
        }),
      };
      req.write(jsonEncode(payload));
      final resp = await req.close();
      if (resp.statusCode == HttpStatus.ok) return true;
      await resp.drain<void>();
      stderr.writeln('Failed to register PAT (${resp.statusCode})');
      return false;
    } catch (e) {
      stderr.writeln('FirestoreRestClient: Error registering PAT: $e');
      return false;
    }
  }
}
