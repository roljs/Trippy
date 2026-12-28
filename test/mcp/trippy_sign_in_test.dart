import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/mcp/trippy_mcp_server.dart';
import 'package:trippy/mcp/trippy_mcp_service.dart';
import 'package:trippy/mcp/trippy_sign_in.dart';
import 'package:trippy/models/models.dart';

/// Keeps documents with a version for each, as the real database does.
class _Store extends FirestoreRestClient {
  final docs = <String, ({Map<String, dynamic> data, String version})>{};
  bool offline = false;
  int _version = 0;

  void _check() {
    if (offline) throw StoreUnavailable();
  }

  void _put(String path, Map<String, Object?> data) => docs[path] = (
    data: FirestoreRestClient.decodeFields(
      FirestoreRestClient.encodeFields(data),
    ),
    version: 'v${_version++}',
  );

  @override
  Future<({Map<String, dynamic> data, String version})?> readDocument(
    String path,
  ) async {
    _check();
    await Future<void>.delayed(Duration.zero);
    return docs[path];
  }

  @override
  Future<void> createDocument(String path, Map<String, Object?> data) async {
    _check();
    if (docs.containsKey(path)) throw StoreUnavailable();
    _put(path, data);
  }

  @override
  Future<bool> updateDocument(
    String path,
    Map<String, Object?> data, {
    String? ifUnchangedSince,
  }) async {
    _check();
    final old = docs[path];
    if (old == null ||
        (ifUnchangedSince != null && old.version != ifUnchangedSince)) {
      return false;
    }
    _put(path, {...old.data, ...data});
    return true;
  }

  @override
  Future<void> deleteDocument(String path) async {
    _check();
    docs.remove(path);
  }

  @override
  Future<Map<String, String>?> verifyIdToken(String idToken) async =>
      switch (idToken) {
        'ann-signed-in' => {'uid': 'ann', 'email': 'ann@example.com'},
        'a-guest' => {'uid': 'guest'},
        _ => null,
      };

  final _trips = [
    for (final who in ['ann', 'ben'])
      Trip(
        id: 'trip_$who',
        title: 'Trip of $who',
        destination: 'Lisbon',
        startDate: DateTime(2027, 5, 2),
        endDate: DateTime(2027, 5, 8),
        ownerId: who,
        inviteCode: 'CODE-$who',
        members: {who: MemberRole.owner},
        createdAt: DateTime(2027),
        updatedAt: DateTime(2027),
      ),
  ];
  final saved = <Activity>[];

  @override
  Future<List<Trip>?> getTrips() async => _trips;
  @override
  Future<List<Activity>?> getActivities(String tripId) async => [];
  @override
  Future<List<Stay>?> getStays(String tripId) async => [];
  @override
  Future<List<Flight>?> getFlights(String tripId) async => [];
  @override
  Future<bool> saveActivity(Activity act) async {
    saved.add(act);
    return true;
  }
}

const publicUrl = 'https://mcp.trippy.example';
const verifier = 'a-verifier-that-is-long-enough-to-be-hard-to-guess-1';
final challenge = base64Url
    .encode(sha256.convert(utf8.encode(verifier)).bytes)
    .replaceAll('=', '');
const claudeReturn = 'https://claude.ai/api/mcp/auth_callback';

void main() {
  late _Store store;
  late TrippyMcpServer server;
  late HttpServer http;
  late HttpClient client;
  late DateTime now;
  late Map<String, Map<String, dynamic>> descriptions;

  setUp(() async {
    HttpOverrides.global = null;
    client = HttpClient();
    store = _Store();
    now = DateTime.now();
    descriptions = {};
    server = TrippyMcpServer(
      service: TrippyMcpService(
        projectId: 'demo',
        isHttpMode: true,
        firestore: store,
      ),
      signIn: TrippySignIn(
        publicUrl: publicUrl,
        webUrl: 'https://trippy.example',
        store: store,
        now: () => now,
        describe: (address) async =>
            descriptions['$address'] ?? (throw const HttpException('none')),
      ),
    );
    http = await server.startHttpServer(port: 0);
  });

  tearDown(() async {
    client.close(force: true);
    await server.stop();
  });

  group('Apple\'s answer', () {
    Future<Uri> handedOn(Map<String, String> said) async {
      final request = await client.post('localhost', http.port, '/apple/return')
        ..followRedirects = false
        ..headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
        )
        ..write(Uri(queryParameters: said).query);
      final response = await request.close();
      await response.drain<void>();
      expect(response.statusCode, HttpStatus.seeOther);
      expect(response.headers.value('cache-control'), 'no-store');
      return Uri.parse(response.headers.value('location')!);
    }

    test('goes to the app only, behind the #, without the code', () async {
      final to = await handedOn({
        'state': 's&x=1',
        'code': 'secret',
        'id_token': 'a.b.c',
        'redirect_uri': 'https://evil.example',
        'user': '{"name":{"firstName":"Ann","lastName":"Berg"}}',
      });
      expect('${to.removeFragment()}', 'https://trippy.example/apple');
      expect(Uri.splitQueryString(to.fragment), {
        'state': 's&x=1',
        'id_token': 'a.b.c',
        'name': 'Ann Berg',
      });
    });

    test('can be that the user canceled, or make no sense', () async {
      final to = await handedOn({
        'state': 's',
        'error': 'user_cancelled_authorize',
        'user': 'not json',
      });
      expect(Uri.splitQueryString(to.fragment), {
        'state': 's',
        'error': 'user_cancelled_authorize',
      });
    });
  });

  Future<({int status, String body, HttpHeaders headers})> send(
    String method,
    String path, {
    Object? body,
    String? bearer,
  }) async {
    final req = await client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:${http.port}$path'),
    );
    req.followRedirects = false;
    if (bearer != null) req.headers.set('authorization', 'Bearer $bearer');
    if (body is Map<String, String>) {
      req.headers.set('content-type', 'application/x-www-form-urlencoded');
      req.write(Uri(queryParameters: body).query);
    } else if (body != null) {
      req.add(utf8.encode(jsonEncode(body)));
    }
    final resp = await req.close();
    return (
      status: resp.statusCode,
      body: await utf8.decoder.bind(resp).join(),
      headers: resp.headers,
    );
  }

  Map<String, dynamic> json(
    ({int status, String body, HttpHeaders headers}) r,
  ) => jsonDecode(r.body) as Map<String, dynamic>;

  Future<String> register({
    String name = 'Claude',
    List<String> returnsTo = const [claudeReturn],
  }) async {
    final r = await send(
      'POST',
      '/register',
      body: <String, Object>{'client_name': name, 'redirect_uris': returnsTo},
    );
    expect(r.status, 201);
    return json(r)['client_id'] as String;
  }

  Map<String, String> asking(
    String clientId, [
    Map<String, String?> change = const {},
  ]) => {
    for (final MapEntry(:key, :value) in {
      'response_type': 'code',
      'client_id': clientId,
      'redirect_uri': claudeReturn,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'state': 'the state',
      'resource': '$publicUrl/mcp',
      ...change,
    }.entries)
      key: ?value,
  };

  String authorize(Map<String, String> asked) =>
      '${Uri(path: '/authorize', queryParameters: asked)}';

  Future<Uri> answer(
    Map<String, String> asked, {
    bool allow = true,
    String? user = 'ann-signed-in',
  }) async {
    final r = await send(
      'POST',
      '/authorize/answer',
      body: {'request': asked, 'allow': allow},
      bearer: user,
    );
    expect(r.status, 200, reason: r.body);
    return Uri.parse(json(r)['to'] as String);
  }

  Future<({int status, String body, HttpHeaders headers})> exchange(
    String clientId,
    String code, [
    Map<String, String> change = const {},
  ]) => send(
    'POST',
    '/token',
    body: {
      'grant_type': 'authorization_code',
      'client_id': clientId,
      'code': code,
      'redirect_uri': claudeReturn,
      'code_verifier': verifier,
      'resource': '$publicUrl/mcp',
      ...change,
    },
  );

  Future<({int status, String body, HttpHeaders headers})> renew(
    String clientId,
    Object? renewal,
  ) => send(
    'POST',
    '/token',
    body: {
      'grant_type': 'refresh_token',
      'client_id': clientId,
      'refresh_token': '$renewal',
    },
  );

  /// Goes through the whole sign-in.
  Future<(String, Map<String, dynamic>)> connect({String? scope}) async {
    final id = await register();
    final back = await answer(asking(id, {'scope': scope}));
    final r = await exchange(id, back.queryParameters['code']!);
    expect(r.status, 200, reason: r.body);
    return (id, json(r));
  }

  Future<({int status, String body, HttpHeaders headers})> use(
    Object? access, [
    String tool = 'trippy_list_trips',
    Map<String, Object?> args = const {},
  ]) => send(
    'POST',
    '/mcp',
    bearer: '$access',
    body: {
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'tools/call',
      'params': {'name': tool, 'arguments': args},
    },
  );

  Iterable<String> connections() =>
      store.docs.keys.where((k) => k.startsWith('mcp_connections/'));

  group('Finding the way in', () {
    test(
      'without access, a caller is told where to sign in and gets no trips',
      () async {
        for (final path in ['/mcp', '/api/trips', '/sse']) {
          final r = await send(
            path == '/mcp' ? 'POST' : 'GET',
            path,
            body: path == '/mcp'
                ? {'jsonrpc': '2.0', 'id': 1, 'method': 'initialize'}
                : null,
          );
          expect(r.status, 401, reason: path);
          expect(
            r.headers.value('www-authenticate'),
            contains(
              'resource_metadata="$publicUrl/.well-known/'
              'oauth-protected-resource/mcp"',
            ),
          );
          expect(r.body, isNot(contains('trip_')));
        }
      },
    );

    test('says what it supports', () async {
      final resource = json(
        await send('GET', '/.well-known/oauth-protected-resource/mcp'),
      );
      expect(resource['resource'], '$publicUrl/mcp');
      expect(resource['authorization_servers'], [publicUrl]);
      final own = json(
        await send('GET', '/.well-known/oauth-authorization-server'),
      );
      expect(own['issuer'], publicUrl);
      expect(own['code_challenge_methods_supported'], ['S256']);
      expect(own['client_id_metadata_document_supported'], isTrue);
      for (final name in ['authorization', 'token', 'registration']) {
        expect(own['${name}_endpoint'], startsWith(publicUrl));
      }
    });
  });

  group('Connecting', () {
    test(
      'an assistant that the user allowed sees the trips of that user',
      () async {
        final id = await register();
        final asked = asking(id);
        final page = await send('GET', authorize(asked));
        expect(page.status, 302);
        final to = Uri.parse(page.headers.value('location')!);
        expect('${to.origin}${to.path}', 'https://trippy.example/allow');
        expect(to.queryParameters, asked);

        final shown = json(
          await send(
            'GET',
            '${Uri(path: '/authorize/check', queryParameters: asked)}',
          ),
        );
        expect(shown, {
          'name': 'Claude',
          'website': 'claude.ai',
          'known': true,
          'canChange': true,
        });
        expect(connections(), isEmpty);

        final back = await answer(asked);
        expect('$back', startsWith('$claudeReturn?'));
        expect(back.queryParameters['state'], 'the state');
        expect(back.queryParameters['iss'], publicUrl);

        final given = json(await exchange(id, back.queryParameters['code']!));
        expect(given['token_type'], 'Bearer');
        expect(given['expires_in'], 3600);
        final trips = await use(given['access_token']);
        expect(trips.status, 200);
        expect(trips.body, contains('trip_ann'));
        expect(trips.body, isNot(contains('trip_ben')));
        expect(trips.body, isNot(contains('CODE-ann')));

        final connection = store.docs[connections().single]!.data;
        expect(connection['userId'], 'ann');
        expect(connection['name'], 'Claude');
        expect(connection['website'], 'claude.ai');
        expect(connection['lastUsedAt'], isNotNull);
        for (final token in [given['access_token'], given['refresh_token']]) {
          final secret = '$token'.split('_').last;
          expect('${store.docs}', isNot(contains(secret)));
        }
      },
    );

    test('an app can introduce itself with a web page', () async {
      const id = 'https://claude.ai/oauth/client';
      descriptions[id] = {
        'client_id': id,
        'client_name': 'Claude',
        'redirect_uris': [claudeReturn],
      };
      final back = await answer(asking(id));
      final r = await exchange(id, back.queryParameters['code']!);
      expect(r.status, 200);

      // A page that speaks for another app
      descriptions['https://other.example/x'] = descriptions[id]!;
      final other = await send(
        'GET',
        authorize(asking('https://other.example/x')),
      );
      expect(other.status, 400);
    });

    test('Muse uses the description on Trippy\'s website', () async {
      final muse = jsonDecode(
        File('web/clients/muse.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final id = muse['client_id'] as String;
      descriptions[id] = muse;
      final asked = asking(id, {
        'redirect_uri': (muse['redirect_uris'] as List).single,
      });
      final shown = json(
        await send(
          'GET',
          '${Uri(path: '/authorize/check', queryParameters: asked)}',
        ),
      );
      expect(shown['name'], 'Muse');
      expect(shown['website'], 'agent.meta.ai');
      expect(shown['known'], isTrue);
      final back = await answer(asked);
      expect(back.host, 'agent.meta.ai');
      final given = await exchange(id, back.queryParameters['code']!, {
        'redirect_uri': (muse['redirect_uris'] as List).single,
      });
      expect(given.status, 200);
    });

    test('Cursor in the cloud, which Grok Bot uses, is known by its website', () async {
      const back = 'https://www.cursor.com/agents/mcp/oauth/callback';
      final id = await register(name: 'Cursor', returnsTo: [back]);
      final shown = json(
        await send(
          'GET',
          '${Uri(path: '/authorize/check', queryParameters: asking(id, {'redirect_uri': back}))}',
        ),
      );
      expect(shown['name'], 'Cursor');
      expect(shown['website'], 'www.cursor.com');
      expect(shown['known'], isTrue);
    });

    test(
      'programs on the own computer may use another port each time',
      () async {
        final id = await register(
          name: 'Coding tool',
          returnsTo: ['http://127.0.0.1:1234/callback'],
        );
        final asked = asking(id, {
          'redirect_uri': 'http://127.0.0.1:5678/callback',
        });
        final back = await answer(asked);
        expect(back.port, 5678);
        final shown = json(
          await send(
            'GET',
            '${Uri(path: '/authorize/check', queryParameters: asked)}',
          ),
        );
        expect(shown['website'], isNull);
        for (final other in [
          'http://127.0.0.1:5678/other',
          'http://localhost:5678/callback',
        ]) {
          final r = await send(
            'GET',
            authorize(asking(id, {'redirect_uri': other})),
          );
          expect(r.status, 400, reason: other);
        }
      },
    );

    test('the user does not allow it', () async {
      final id = await register();
      final back = await answer(asking(id), allow: false, user: null);
      expect(back.queryParameters['error'], 'access_denied');
      expect(back.queryParameters['code'], isNull);
      expect(store.docs, isEmpty);
    });

    test('only somebody with an account can allow it', () async {
      final id = await register();
      for (final user in [null, 'forged', 'a-guest']) {
        final r = await send(
          'POST',
          '/authorize/answer',
          body: {'request': asking(id), 'allow': true},
          bearer: user,
        );
        expect(r.status, 401, reason: '$user');
      }
      expect(store.docs, isEmpty);
    });
  });

  group('Traps', () {
    test('a familiar name with another website is not known', () async {
      final id = await register(
        name: 'Claude <b>by Anthropic</b>\u202e',
        returnsTo: ['https://evil.example/cb'],
      );
      final asked = asking(id, {'redirect_uri': 'https://evil.example/cb'});
      final shown = json(
        await send(
          'GET',
          '${Uri(path: '/authorize/check', queryParameters: asked)}',
        ),
      );
      expect(shown['known'], isFalse);
      expect(shown['website'], 'evil.example');
      expect(shown['name'], isNot(contains('<')));
      expect(shown['name'], isNot(contains('\u202e')));
    });

    test(
      'nothing is sent to an address that the app did not register',
      () async {
        final id = await register();
        for (final address in [
          'https://evil.example/cb',
          '$claudeReturn/more',
          '$claudeReturn?x=1',
          'https://claude.ai.evil.example/api/mcp/auth_callback',
          'http://claude.ai/api/mcp/auth_callback',
          'javascript:alert(1)',
        ]) {
          final asked = asking(id, {'redirect_uri': address});
          final page = await send('GET', authorize(asked));
          expect(page.status, 400, reason: address);
          expect(page.headers.value('location'), isNull);
          final allowed = await send(
            'POST',
            '/authorize/answer',
            body: {'request': asked, 'allow': true},
            bearer: 'ann-signed-in',
          );
          expect(allowed.status, 400, reason: address);
        }
        expect(store.docs, isEmpty);
      },
    );

    test('unsafe return addresses cannot be registered', () async {
      for (final address in [
        'http://evil.example/cb',
        'javascript:alert(1)',
        'https://user@claude.ai/cb',
        'https://claude.ai/cb#x',
        'cursor://oauth/cb',
        '',
      ]) {
        final r = await send(
          'POST',
          '/register',
          body: <String, Object>{
            'client_name': 'x',
            'redirect_uris': [address],
          },
        );
        expect(r.status, 400, reason: address);
      }
    });

    test('a request without PKCE or for something else is refused', () async {
      final id = await register();
      for (final change in <Map<String, String?>>[
        {'code_challenge': null},
        {'code_challenge_method': 'plain'},
        {'code_challenge_method': null},
        {'code_challenge': 'short'},
        {'response_type': 'token'},
        {'resource': 'https://other.example/mcp'},
      ]) {
        final asked = asking(id, change);
        final r = await send('GET', authorize(asked));
        expect(r.status, 302);
        final to = Uri.parse(r.headers.value('location')!);
        expect(to.host, 'claude.ai');
        expect(to.queryParameters['error'], isNotNull, reason: '$change');
        final allowed = await send(
          'POST',
          '/authorize/answer',
          body: {'request': asked, 'allow': true},
          bearer: 'ann-signed-in',
        );
        expect(allowed.status, 400, reason: '$change');
      }
      expect(store.docs, isEmpty);
    });

    test(
      'a code works once, for its app, with the right proof, for a minute',
      () async {
        final id = await register();
        final other = await register(name: 'Other');
        Future<String> code() async =>
            (await answer(asking(id))).queryParameters['code']!;

        for (final change in [
          {'client_id': other},
          {'code_verifier': 'b$verifier'},
          {'code_verifier': ''},
          {'redirect_uri': 'https://evil.example/cb'},
          {'resource': 'https://other.example/mcp'},
        ]) {
          final r = await exchange(id, await code(), change);
          expect(r.status, 400, reason: '$change');
        }
        final late = await code();
        now = now.add(const Duration(minutes: 1));
        expect((await exchange(id, late)).status, 400);
        expect(connections(), isEmpty);

        final once = await code();
        final given = json(await exchange(id, once));
        expect((await use(given['access_token'])).status, 200);
        expect((await exchange(id, once)).status, 400);
        // Somebody may have stolen the code, so what it gave ends too
        expect((await use(given['access_token'])).status, 401);
      },
    );

    test(
      'a code used twice at the same moment gives access at most once',
      () async {
        final id = await register();
        final code = (await answer(asking(id))).queryParameters['code']!;
        final all = await Future.wait([
          for (var i = 0; i < 8; i++) exchange(id, code),
        ]);
        expect(all.where((r) => r.status == 200).length, lessThanOrEqualTo(1));
        expect(connections().length, lessThanOrEqualTo(1));
      },
    );
  });

  group('Access', () {
    test('ends after an hour and can be renewed', () async {
      final (id, first) = await connect();
      now = now.add(const Duration(hours: 1));
      final over = await use(first['access_token']);
      expect(over.status, 401);
      expect(over.headers.value('www-authenticate'), contains('invalid_token'));

      final second = json(await renew(id, first['refresh_token']));
      expect(second['refresh_token'], isNot(first['refresh_token']));
      expect((await use(second['access_token'])).status, 200);
      expect(connections(), hasLength(1));
    });

    test('a renewal that is used again ends the connection', () async {
      final (id, first) = await connect();
      final second = json(await renew(id, first['refresh_token']));
      final again = await renew(id, first['refresh_token']);
      expect(again.status, 400);
      expect(json(again)['error'], 'invalid_grant');
      expect((await use(second['access_token'])).status, 401);
      expect((await renew(id, second['refresh_token'])).status, 400);
      expect(connections(), isEmpty);
    });

    test('noting the last use does not get in the way of a renewal', () async {
      final (id, first) = await connect();
      final all = await Future.wait([
        use(first['access_token']),
        renew(id, first['refresh_token']),
        use(first['access_token']),
      ]);
      expect(all[1].status, 200);
      expect(connections(), hasLength(1));
    });

    test('ends after 90 days without use', () async {
      final (id, first) = await connect();
      now = now.add(const Duration(days: 60));
      final second = json(await renew(id, first['refresh_token']));
      now = now.add(const Duration(days: 89));
      final third = json(await renew(id, second['refresh_token']));
      now = now.add(const Duration(days: 90));
      expect((await renew(id, third['refresh_token'])).status, 400);
    });

    test(
      'disconnecting one assistant ends it at once, and only that one',
      () async {
        final (_, first) = await connect();
        final path = connections().single;
        final (_, second) = await connect();
        store.docs.remove(path);
        expect((await use(first['access_token'])).status, 401);
        expect((await use(second['access_token'])).status, 200);
      },
    );

    test('an app can give its access back', () async {
      final (_, given) = await connect();
      final wrong = '${given['access_token']}'.replaceRange(
        '${given['access_token']}'.length - 4,
        null,
        '0000',
      );
      expect(
        (await send('POST', '/revoke', body: {'token': wrong})).status,
        200,
      );
      expect(connections(), hasLength(1));
      await send(
        'POST',
        '/revoke',
        body: {'token': '${given['access_token']}'},
      );
      expect(connections(), isEmpty);
    });

    test('for reading only, nothing can be changed', () async {
      final (_, given) = await connect(scope: 'trips.read');
      expect(given['scope'], 'trips.read');
      final change = {
        'tripId': 'trip_ann',
        'date': '2027-05-04',
        'startTime': '09:00',
        'title': 'New',
        'category': 'attraction',
      };
      expect((await use(given['access_token'])).body, contains('trip_ann'));
      final refused = await use(
        given['access_token'],
        'trippy_create_activity',
        change,
      );
      expect(refused.body, contains('not to change them'));
      expect(store.saved, isEmpty);

      final (_, all) = await connect();
      await use(all['access_token'], 'trippy_create_activity', change);
      expect(store.saved, hasLength(1));
    });

    test('says try again when the database does not answer', () async {
      final (id, given) = await connect();
      store.offline = true;
      expect((await use(given['access_token'])).status, 503);
      expect((await renew(id, given['refresh_token'])).status, 503);
      store.offline = false;
      expect((await use(given['access_token'])).status, 200);
    });
  });

  group('What the tools can do', () {
    test(
      'only the known tools change access, and they say so',
      () async {
        final (_, given) = await connect();
        final r = await send(
          'POST',
          '/mcp',
          bearer: '${given['access_token']}',
          body: {'jsonrpc': '2.0', 'id': 1, 'method': 'tools/list'},
        );
        final tools = ((json(r)['result'] as Map)['tools'] as List).cast<Map>();
        expect(tools, isNotEmpty);
        for (final tool in tools) {
          final name = '${tool['name']}'.replaceFirst('trippy_', '');
          expect(name, isNot(matches('delete_trip|delete_group')));
          // A new tool that touches access needs a decision, not only code
          if (const {
            'get_invitation', 'set_group_sharing', 'manage_access', //
          }.contains(name)) {
            continue;
          }
          expect(name, isNot(matches('invit|shar|member|access')));
          final inputs = (tool['inputSchema'] as Map)['properties'] as Map;
          expect(
            inputs.keys.join(' '),
            isNot(
              matches(RegExp('role|invite|member|visib', caseSensitive: false)),
            ),
          );
          final hints = tool['annotations'] as Map;
          expect(
            hints['readOnlyHint'],
            name.contains(RegExp('list|get')),
          );
        }
      },
    );
  });

  test('addresses inside a network are not public', () {
    for (final inside in [
      '127.0.0.1',
      '10.1.2.3',
      '172.20.0.1',
      '192.168.1.1',
      '169.254.169.254',
      '100.64.0.1',
      '0.0.0.0',
      '224.0.0.1',
      '::1',
      'fd00::1',
      'fe80::1',
      '::ffff:169.254.169.254',
      '2002:7f00:1::',
      '64:ff9b::a9fe:a9fe',
    ]) {
      expect(isPublicAddress(InternetAddress(inside)), isFalse, reason: inside);
    }
    for (final outside in ['160.79.104.10', '2607:f8b0:4004:800::200e']) {
      expect(
        isPublicAddress(InternetAddress(outside)),
        isTrue,
        reason: outside,
      );
    }
  });
}
