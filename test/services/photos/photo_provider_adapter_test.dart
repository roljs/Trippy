import 'dart:convert';
import 'dart:typed_data';
import 'package:cross_file/cross_file.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/photos/photo_auth.dart';
import 'package:trippy/services/photos/photo_provider_adapter.dart';

class _MemoryStore implements PhotoTokenStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _Token implements PhotoTokenSource {
  @override
  Future<String> accessToken() async => 'token';

  @override
  Future<void> connect() async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<bool> isConnected() async => true;
}

void main() {
  final requests = <http.Request>[];
  setUp(requests.clear);

  /// Answers by "METHOD path", and records every request.
  http.Client client(Map<String, Object> answers) => MockClient((r) async {
        requests.add(r);
        final answer = answers['${r.method} ${r.url.path}'];
        return switch (answer) {
          null => http.Response('{}', 404),
          final int status => http.Response('', status),
          final String text => http.Response(text, 200),
          _ => http.Response.bytes(utf8.encode(jsonEncode(answer)), 200),
        };
      });

  XFile file(String name, int size) =>
      XFile.fromData(Uint8List(size), name: name, path: name);

  group('OAuth', () {
    late _MemoryStore store;
    late DateTime now;
    late Map<String, dynamic> answer;
    late int status;
    late Uri opened;

    OAuthTokenSource source({String? state}) => OAuthTokenSource(
          authorizeUrl: Uri.parse('https://login.example.com/authorize'),
          tokenUrl: Uri.parse('https://login.example.com/token'),
          clientId: 'client',
          redirectUri: 'com.roljs.trippy://oauth/callback',
          scopes: const ['a', 'b'],
          storageKey: 'key',
          store: store,
          now: () => now,
          client: MockClient((r) async {
            requests.add(r);
            return http.Response(jsonEncode(answer), status);
          }),
          browser: (url, scheme) async {
            opened = url;
            expect(scheme, 'com.roljs.trippy');
            final back = state ?? url.queryParameters['state'];
            return 'com.roljs.trippy://oauth/callback?code=abc&state=$back';
          },
        );

    setUp(() {
      store = _MemoryStore();
      now = DateTime(2027);
      status = 200;
      answer = {'access_token': 'one', 'refresh_token': 'r', 'expires_in': 3600};
    });

    test('proves with PKCE that the same app finishes the sign-in', () async {
      final auth = source();
      expect(await auth.isConnected(), isFalse);
      await auth.connect();
      final verifier = requests.single.bodyFields['code_verifier']!;
      expect(
        opened.queryParameters['code_challenge'],
        base64Url
            .encode(sha256.convert(ascii.encode(verifier)).bytes)
            .replaceAll('=', ''),
      );
      expect(opened.queryParameters['scope'], 'a b');
      expect(await auth.isConnected(), isTrue);
      expect(await auth.accessToken(), 'one');
    });

    test('refuses an answer to a sign-in it did not start', () async {
      await expectLater(source(state: 'other').connect(), throwsStateError);
      expect(requests, isEmpty);
      expect(store.values, isEmpty);
    });

    test('renews an old token once and keeps the refresh token', () async {
      final auth = source();
      await auth.connect();
      now = now.add(const Duration(hours: 1));
      answer = {'access_token': 'two', 'expires_in': 3600};
      expect(
        await Future.wait([auth.accessToken(), auth.accessToken()]),
        ['two', 'two'],
      );
      expect(requests, hasLength(2));
      now = now.add(const Duration(hours: 1));
      answer = {'access_token': 'three'};
      expect(await auth.accessToken(), 'three');
      expect(requests.last.bodyFields['refresh_token'], 'r');
    });

    test('asks to connect again once access was withdrawn', () async {
      final auth = source();
      await auth.connect();
      now = now.add(const Duration(days: 90));
      status = 400;
      await expectLater(
          auth.accessToken(), throwsA(isA<PhotoAuthRequired>()));
      expect(await auth.isConnected(), isFalse);
    });

    test('stays connected when the service is down', () async {
      final auth = source();
      await auth.connect();
      now = now.add(const Duration(days: 1));
      status = 503;
      await expectLater(auth.accessToken(), throwsStateError);
      expect(await auth.isConnected(), isTrue);
    });
  });

  test('link-only services never claim to upload', () async {
    for (final type in PhotoProviderType.values) {
      final adapter = LinkOnlyPhotoAdapter(type);
      expect(adapter.supportsDirectUpload, isFalse);
      expect(adapter.supportsConsolidatedFeed, isFalse);
      expect(await adapter.isConnected(), isFalse);
      await expectLater(
        adapter.uploadPhotos(externalAlbumId: 'x', files: []),
        throwsUnsupportedError,
      );
    }
  });

  group('Lightroom', () {
    const guard = 'while (1) {}\n';
    LightroomPhotoAdapter adapter(Map<String, Object> answers) =>
        LightroomPhotoAdapter(
          auth: _Token(),
          clientId: 'key',
          client: client({
            'GET /v2/catalog': '$guard{"id":"cat"}',
            ...answers,
          }),
        );

    test('lists albums and photos with their local time', () async {
      final lightroom = adapter({
        'GET /v2/catalogs/cat/albums': '$guard${jsonEncode({
              'resources': [
                {
                  'id': 'al',
                  'subtype': 'collection',
                  'payload': {'name': 'Lisbon'},
                },
                {'id': 'folder', 'subtype': 'collection_set'},
              ],
            })}',
        'GET /v2/catalogs/cat/albums/al/assets': '$guard${jsonEncode({
              'resources': [
                {
                  'asset': {
                    'id': 'p1',
                    'payload': {'captureDate': '2027-05-02T23:30:00Z'},
                  },
                },
                {
                  'asset': {
                    'id': 'p2',
                    'payload': {'captureDate': '0000-00-00T00:00:00'},
                  },
                },
              ],
            })}',
      });
      final albums = await lightroom.listUserAlbums();
      expect(albums.map((a) => a.title), ['Lisbon']);
      final photos = await lightroom.fetchAlbumPhotos('al');
      expect(photos[0].capturedAt, DateTime(2027, 5, 2, 23, 30));
      expect(photos[1].capturedAt, isNull);
      expect(photos[0].thumbnailUrl,
          'https://lr.adobe.io/v2/catalogs/cat/assets/p1/renditions/640');
      expect(photos[0].headers,
          {'Authorization': 'Bearer token', 'X-API-Key': 'key'});
    });

    test('an upload creates the photo, sends it, then adds it', () async {
      final lightroom = LightroomPhotoAdapter(
        auth: _Token(),
        clientId: 'key',
        client: MockClient((r) async {
          requests.add(r);
          return http.Response('$guard{"id":"cat"}', 200);
        }),
      );
      final progress = <int>[];
      await lightroom.uploadPhotos(
        externalAlbumId: 'al',
        files: [file('a.jpg', 3)],
        onProgress: (done, _) => progress.add(done),
      );
      final puts = requests.where((r) => r.method == 'PUT').toList();
      final id = puts[0].url.pathSegments.last;
      expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(puts[1].url.path, '/v2/catalogs/cat/assets/$id/master');
      expect(puts[1].bodyBytes, hasLength(3));
      expect(puts[2].url.path, '/v2/catalogs/cat/albums/al/assets');
      expect(puts[2].body, contains(id));
      expect(progress, [0, 1]);
    });
  });

  group('OneDrive', () {
    test('reads a folder by ID or sharing link, page by page', () async {
      var page = 0;
      final oneDrive = OneDrivePhotoAdapter(
        auth: _Token(),
        client: MockClient((r) async {
          requests.add(r);
          page++;
          return http.Response(
            jsonEncode({
              if (page == 1)
                '@odata.nextLink': 'https://graph.microsoft.com/v1.0/next',
              'value': [
                {
                  'id': 'p$page',
                  'file': {'mimeType': 'image/heic'},
                  'photo': {'takenDateTime': '2027-05-03T08:00:00Z'},
                  'thumbnails': [
                    {
                      'medium': {'url': 'm'},
                      'large': {'url': 'l'},
                    },
                  ],
                },
                {
                  'id': 'doc',
                  'file': {'mimeType': 'application/pdf'},
                },
              ],
            }),
            200,
          );
        }),
      );
      final photos = await oneDrive.fetchAlbumPhotos('drive/item');
      expect(photos.map((p) => p.id), ['p1', 'p2']);
      expect(photos.first.capturedAt, DateTime(2027, 5, 3, 8));
      expect(requests.first.url.path, '/v1.0/drives/drive/items/item/children');

      final shared = oneDrive.albumIdFromUrl('https://1drv.ms/f/abc')!;
      expect(shared, startsWith('u!'));
      await oneDrive.fetchAlbumPhotos(shared);
      expect(requests.last.url.path, contains('/shares/'));
      expect(oneDrive.albumIdFromUrl('https://example.com/x'), isNull);
    });

    test('large photos go up in parts', () async {
      final oneDrive = OneDrivePhotoAdapter(
        auth: _Token(),
        client: MockClient((r) async {
          requests.add(r);
          return http.Response(
            '{"uploadUrl":"https://up.example.com/session"}',
            200,
          );
        }),
      );
      const size = OneDrivePhotoAdapter.chunkSize + 10;
      await oneDrive.uploadPhotos(
        externalAlbumId: 'drive/item',
        files: [file('small.jpg', 5), file('big one.jpg', size)],
      );
      expect(requests[0].url.path,
          '/v1.0/drives/drive/items/item:/small.jpg:/content');
      expect(requests[1].url.path, endsWith('big%20one.jpg:/createUploadSession'));
      final parts = requests.skip(2).toList();
      expect(parts.map((r) => r.headers['Content-Range']), [
        'bytes 0-${OneDrivePhotoAdapter.chunkSize - 1}/$size',
        'bytes ${OneDrivePhotoAdapter.chunkSize}-${size - 1}/$size',
      ]);
      expect(parts.first.headers.containsKey('Authorization'), isFalse);
    });
  });

  group('Google Drive', () {
    test('lists photos with the time the camera wrote', () async {
      final drive = GoogleDrivePhotoAdapter(
        auth: _Token(),
        client: client({
          'GET /drive/v3/files': {
            'files': [
              {
                'id': 'p',
                'thumbnailLink': 'https://lh3.example.com/x=s220',
                'imageMediaMetadata': {'time': '2027:05:02 10:15:00'},
              },
            ],
          },
        }),
      );
      final photo = (await drive.fetchAlbumPhotos("f' or '1'='1")).single;
      expect(photo.capturedAt, DateTime(2027, 5, 2, 10, 15));
      expect(photo.fullUrl, 'https://lh3.example.com/x=s2048');
      expect(requests.single.url.queryParameters['q'],
          startsWith("'for11' in parents"));
      expect(
        drive.albumIdFromUrl('https://drive.google.com/drive/folders/A-b_1?x=1'),
        'A-b_1',
      );
    });

    test('uploads the photo with its folder', () async {
      final drive = GoogleDrivePhotoAdapter(
        auth: _Token(),
        client: client({'POST /upload/drive/v3/files': <String, Object>{}}),
      );
      await drive.uploadPhotos(
          externalAlbumId: 'folder', files: [file('a.png', 2)]);
      final body = latin1.decode(requests.single.bodyBytes);
      expect(body, contains('"parents":["folder"]'));
      expect(body, contains('Content-Type: image/png'));
    });
  });

  test('a failed upload reports how far it got', () async {
    var calls = 0;
    final drive = GoogleDrivePhotoAdapter(
      auth: _Token(),
      client: MockClient(
          (_) async => http.Response('{}', ++calls == 2 ? 500 : 200)),
    );
    var done = 0;
    await expectLater(
      drive.uploadPhotos(
        externalAlbumId: 'f',
        files: [file('a.jpg', 1), file('b.jpg', 1), file('c.jpg', 1)],
        onProgress: (completed, _) => done = completed,
      ),
      throwsA(isA<PhotoServiceException>()),
    );
    expect(done, 1);
    expect(calls, 2);
  });
}
