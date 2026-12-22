import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/mcp/trippy_mcp_server.dart';
import 'package:trippy/mcp/trippy_mcp_service.dart';
import 'package:trippy/models/models.dart';

const annKey = 'trippy_pat_ann';
const benKey = 'trippy_pat_ben';

Trip _trip(String id, String owner, {Map<String, MemberRole> also = const {}}) =>
    Trip(
      id: id,
      title: 'Trip $id',
      destination: 'Lisbon',
      startDate: DateTime(2027, 5, 2),
      endDate: DateTime(2027, 5, 8),
      ownerId: owner,
      inviteCode: 'CODE-$id',
      members: {owner: MemberRole.owner, ...also},
      createdAt: DateTime(2027),
      updatedAt: DateTime(2027),
    );

Activity _activity(String id, String tripId) => Activity(
      id: id,
      tripId: tripId,
      date: DateTime(2027, 5, 3),
      startTime: '10:00',
      title: 'Activity $id',
      category: ActivityCategory.attraction,
    );

/// Holds everybody's trips, as the real database does, and answers slowly
/// enough for requests to overlap.
class _FakeFirestore extends FirestoreRestClient {
  final trips = {
    'ann1': _trip('ann1', 'ann', also: {'cat': MemberRole.viewer}),
    'ben1': _trip('ben1', 'ben'),
  };
  final activities = {
    'ann1': {'a1': _activity('a1', 'ann1')},
    'ben1': {'b1': _activity('b1', 'ben1')},
  };
  bool offline = false;
  int _calls = 0;

  Future<void> _wait() =>
      Future<void>.delayed(Duration(milliseconds: _calls++ % 7));

  @override
  Future<List<Trip>?> getTrips() async {
    await _wait();
    return offline ? null : trips.values.toList();
  }

  @override
  Future<List<Activity>?> getActivities(String tripId) async {
    await _wait();
    return activities[tripId]?.values.toList();
  }

  @override
  Future<List<Stay>?> getStays(String tripId) async => [];
  @override
  Future<List<Flight>?> getFlights(String tripId) async => [];
  @override
  Future<List<PhotoAlbum>?> getPhotoAlbums(
          {String? tripId, String? groupId}) async =>
      [];

  @override
  Future<bool> saveActivity(Activity act) async {
    await _wait();
    activities.putIfAbsent(act.tripId, () => {})[act.id] = act;
    return true;
  }

  @override
  Future<bool> deleteActivity(String tripId, String activityId) async {
    activities[tripId]?.remove(activityId);
    return true;
  }

  @override
  Future<Map<String, dynamic>?> lookupPersonalAccessToken(String raw) async {
    await _wait();
    return switch (raw) {
      annKey => {'userId': 'ann', 'userEmail': 'ann@example.com', 'name': 'k'},
      benKey => {'userId': 'ben', 'userEmail': 'ben@example.com', 'name': 'k'},
      'trippy_pat_cat' => {'userId': 'cat', 'userEmail': 'cat@example.com'},
      // The email next to a key is written by the key's owner
      'trippy_pat_mallory' => {
          'userId': 'mallory',
          'userEmail': 'ann@example.com',
        },
      _ => null,
    };
  }

  @override
  Future<String?> lookupUidByEmail(String email) async =>
      email == 'ann@example.com' ? 'ann' : null;

  @override
  Future<Map<String, String>?> verifyIdToken(String idToken) async =>
      idToken == 'real.id.token' ? {'uid': 'ann', 'email': 'ann@example.com'} : null;
}

void main() {
  late _FakeFirestore db;
  late TrippyMcpServer server;
  late HttpServer http;
  late HttpClient client;

  Future<void> start({String? passcode, String? userId}) async {
    db = _FakeFirestore();
    server = TrippyMcpServer(
      service: TrippyMcpService(
        projectId: 'demo',
        isHttpMode: true,
        firestore: db,
        serverApiKey: passcode,
        initialUserId: userId,
      ),
    );
    http = await server.startHttpServer(port: 0);
  }

  setUp(() async {
    HttpOverrides.global = null;
    client = HttpClient();
    await start();
  });

  tearDown(() async {
    client.close(force: true);
    await server.stop();
  });

  Future<({int status, String body})> send(
    String method,
    String path, {
    Object? body,
    String? key,
    Map<String, String> headers = const {},
  }) async {
    final req = await client.openUrl(
        method, Uri.parse('http://127.0.0.1:${http.port}$path'));
    if (key != null) req.headers.set('authorization', 'Bearer $key');
    headers.forEach(req.headers.set);
    if (body != null) req.write(jsonEncode(body));
    final resp = await req.close();
    return (status: resp.statusCode, body: await utf8.decoder.bind(resp).join());
  }

  Map<String, Object?> call(String tool, [Map<String, Object?> args = const {}]) => {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': {'name': tool, 'arguments': args},
      };

  Future<Map<String, dynamic>> tool(String name,
      {String? key, Map<String, Object?> args = const {}}) async {
    final r = await send('POST', '/mcp', body: call(name, args), key: key);
    return (jsonDecode(r.body) as Map)['result'] as Map<String, dynamic>;
  }

  Future<List<Object?>> tripIds(String? key) async {
    final data = (await tool('trippy_list_trips', key: key))['data'] as Map;
    return [for (final t in data['trips'] as List) (t as Map)['id']];
  }

  group('Callers are kept apart', () {
    test('a request without a key gets nothing of the previous caller', () async {
      expect(await tripIds(annKey), ['ann1']);

      final health = await send('GET', '/health');
      expect(health.body, isNot(contains('ann')));
      expect(await tripIds(null), isNot(contains('ann1')));
      final rest = await send('GET', '/api/trips');
      expect(rest.body, isNot(contains('ann')));
      final details = await tool('trippy_get_trip_details',
          args: {'tripId': 'ann1'});
      expect('$details', isNot(contains('Activity a1')));
    });

    test('overlapping requests of two users never mix', () async {
      await Future.wait([
        for (var i = 0; i < 50; i++)
          () async {
            final (key, own) = i.isEven ? (annKey, 'ann1') : (benKey, 'ben1');
            expect(await tripIds(key), [own]);
            await tool('trippy_create_activity', key: key, args: {
              'tripId': own,
              'date': '2027-05-04',
              'startTime': '09:00',
              'title': 'New for $own',
              'category': 'attraction',
            });
          }(),
      ]);
      for (final id in ['ann1', 'ben1']) {
        final titles = db.activities[id]!.values.map((a) => a.title);
        expect(titles.where((t) => t == 'New for $id'), hasLength(25));
        expect(titles, hasLength(26));
      }
    });

    test('a key that is not valid is refused and changes nothing', () async {
      expect(await tripIds(annKey), ['ann1']);
      for (final bad in ['trippy_pat_wrong', 'a.b.c']) {
        final r = await send('POST', '/mcp',
            body: call('trippy_list_trips'), key: bad);
        expect(r.status, HttpStatus.unauthorized);
        expect(r.body, isNot(contains('ann')));
      }
      expect(await tripIds(annKey), ['ann1']);
    });

    test('a Firebase sign-in was not made for this server, so it is refused',
        () async {
      final r = await send('POST', '/mcp',
          body: call('trippy_list_trips'), key: 'real.id.token');
      expect(r.status, HttpStatus.unauthorized);
    });

    test('messages go only to the connection that sent them', () async {
      Future<(StringBuffer, String)> connect(String key) async {
        final req = await client
            .getUrl(Uri.parse('http://127.0.0.1:${http.port}/sse?key=$key'));
        final got = StringBuffer();
        final endpoint = Completer<String>();
        utf8.decoder.bind(await req.close()).listen((s) {
          got.write(s);
          final m = RegExp(r'data: (/messages\S*)').firstMatch('$got');
          if (m != null && !endpoint.isCompleted) endpoint.complete(m[1]!);
        }, onError: (_) {});
        return (got, await endpoint.future);
      }

      final (annGot, annUrl) = await connect(annKey);
      final (benGot, benUrl) = await connect(benKey);
      final sent =
          await send('POST', annUrl, body: call('trippy_list_trips'));
      expect(sent.status, HttpStatus.accepted);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect('$annGot', contains('ann1'));
      expect('$benGot', isNot(contains('ann1')));

      // Knowing somebody's connection is not enough to use it
      final id = Uri.parse(benUrl).queryParameters['sessionId'];
      final other = await send('POST', '/messages?sessionId=$id&key=$annKey',
          body: call('trippy_list_trips'));
      expect(other.status, HttpStatus.notFound);
      expect('$benGot', isNot(contains('ann1')));
    });
  });

  group('Only members can touch a trip', () {
    final change = {
      'trippy_update_activity': {'title': 'Taken over'},
      'trippy_delete_activity': <String, Object?>{},
    };

    test("another user's trip cannot be read, changed or deleted from", () async {
      final read = await tool('trippy_get_trip_details',
          key: benKey, args: {'tripId': 'ann1'});
      expect('$read', isNot(contains('Activity a1')));
      for (final e in change.entries) {
        final r = await tool(e.key,
            key: benKey, args: {'tripId': 'ann1', 'activityId': 'a1', ...e.value});
        expect(r['isError'], isTrue, reason: e.key);
      }
      expect(db.activities['ann1']!['a1']!.title, 'Activity a1');
    });

    test('a Viewer can read but not change', () async {
      expect(await tripIds('trippy_pat_cat'), ['ann1']);
      for (final e in change.entries) {
        final r = await tool(e.key,
            key: 'trippy_pat_cat',
            args: {'tripId': 'ann1', 'activityId': 'a1', ...e.value});
        expect(r['isError'], isTrue, reason: e.key);
        expect('$r', contains('Viewer'));
      }
      expect(db.activities['ann1']!['a1']!.title, 'Activity a1');
    });

    test('the email next to a key does not decide who it belongs to', () async {
      expect(await tripIds('trippy_pat_mallory'), isEmpty);
    });

    test('the list counts the plans of each trip', () async {
      final r = await tool('trippy_list_trips', key: annKey);
      expect('$r'.replaceAll(RegExp(r'[\s"\\]'), ''),
          contains('activitiesCount:1'));
    });

    test('says that trips could not be loaded instead of "none"', () async {
      db.offline = true;
      final r = await tool('trippy_list_trips', key: annKey);
      expect(r['isError'], isTrue);
      expect('$r', contains('could not be loaded'));
    });
  });

  group('No keys for the model', () {
    test('no tool takes, returns or revokes a key', () async {
      final r = await send('POST', '/mcp',
          body: {'jsonrpc': '2.0', 'id': 1, 'method': 'tools/list'}, key: annKey);
      expect(r.body, isNot(contains('trippy_pat')));
      expect(r.body, isNot(matches(RegExp('passcode|apiKey|idToken'))));

      for (final name in [
        'trippy_authenticate',
        'trippy_generate_pat',
        'trippy_revoke_pat',
      ]) {
        final result = await tool(name, key: annKey, args: {'token': benKey});
        expect(result['isError'], isTrue, reason: name);
        expect('$result', isNot(contains('trippy_pat_')));
      }
      expect(await tripIds(annKey), ['ann1']);
    });

    test('errors do not show the inside of the server', () async {
      final r = await tool('trippy_create_activity',
          key: annKey, args: {'tripId': 'ann1'});
      expect(r['isError'], isTrue);
      expect('$r', isNot(contains('.dart')));
    });
  });

  group('Server passcode', () {
    test('opens only the account the server was set up for', () async {
      await server.stop();
      await start(passcode: 'letmein', userId: 'ann');
      expect(await tripIds('letmein'), ['ann1']);
      expect(await tripIds(null), isNot(contains('ann1')));
      final r = await send('POST', '/mcp?email=ben@example.com',
          body: call('trippy_list_trips'), key: 'letmein');
      expect(r.body, isNot(contains('ben1')));
    });

    test('guessing is stopped, while keys keep working', () async {
      await server.stop();
      await start(passcode: 'letmein', userId: 'ann');
      const from = {'x-forwarded-for': '203.0.113.9'};
      for (var i = 0; i < 20; i++) {
        final r = await send('POST', '/mcp',
            body: call('trippy_list_trips'), key: 'guess$i', headers: from);
        expect(r.status, HttpStatus.unauthorized);
      }
      final right = await send('POST', '/mcp',
          body: call('trippy_list_trips'), key: 'letmein', headers: from);
      expect(right.status, HttpStatus.tooManyRequests);
      final withKey = await send('POST', '/mcp',
          body: call('trippy_list_trips'), key: benKey, headers: from);
      expect(withKey.body, contains('ben1'));
    });
  });
}
