import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/mcp/attachment_files.dart';
import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/mcp/trippy_mcp_server.dart';
import 'package:trippy/mcp/trippy_mcp_service.dart';
import 'package:trippy/models/models.dart';

/// A picture of one pixel
const png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
final pngBytes = base64.decode(png);
final pdfBytes = Uint8List.fromList(utf8.encode('%PDF-1.4\nhello\n%%EOF\n'));

Trip _trip(String id, {String? groupId, String owner = 'ann'}) => Trip(
      id: id,
      title: 'Trip $id',
      destination: 'Lisbon',
      startDate: DateTime(2027, 5, 2),
      endDate: DateTime(2027, 5, 8),
      ownerId: owner,
      inviteCode: 'CODE-$id',
      members: {owner: MemberRole.owner, 'vic': MemberRole.viewer},
      groupId: groupId,
      groupPartyName: groupId == null ? null : 'Party of $owner',
      createdAt: DateTime(2027),
      updatedAt: DateTime(2027),
    );

Flight _flight(String id, String tripId, {String? groupId, String? owner}) =>
    Flight(
      id: id,
      tripId: tripId,
      airline: 'TAP',
      flightNumber: 'TP$id',
      departureAirport: 'LIS',
      arrivalAirport: 'OPO',
      departureTime: DateTime(2027, 5, 3, 10),
      arrivalTime: DateTime(2027, 5, 3, 11),
      groupId: groupId,
      ownerTripId: owner,
      ownerPartyName: owner == null ? null : 'Others',
    );

class _Store extends FirestoreRestClient {
  final trips = {
    't1': _trip('t1'),
    't2': _trip('t2', groupId: 'g1'),
    'other': _trip('other', owner: 'ben'),
  };
  final flights = {'1': _flight('1', 't1'), '12': _flight('12', 't1')};
  final stays = {
    's1': Stay(
      id: 's1',
      tripId: 't1',
      type: StayType.hotel,
      name: 'Casa',
      checkInDate: DateTime(2027, 5, 2),
      checkOutDate: DateTime(2027, 5, 4),
    ),
  };
  final activities = {
    'a1': Activity(
      id: 'a1',
      tripId: 't1',
      date: DateTime(2027, 5, 3),
      startTime: '10:00',
      title: 'Museum',
      category: ActivityCategory.attraction,
    ),
  };
  final files = <String, ({List<int> bytes, String mimeType, String owner})>{};
  final docs = <String, ({Map<String, dynamic> data, String version})>{};
  bool canStore = true;
  bool canSave = true;
  int _version = 0;

  void _put(String path, Map<String, Object?> data) => docs[path] = (
        data: FirestoreRestClient.decodeFields(
            FirestoreRestClient.encodeFields(data)),
        version: 'v${_version++}',
      );

  @override
  Future<String?> storeFile(String path, List<int> bytes,
      {required String mimeType, required String owner}) async {
    if (!canStore) return null;
    files[path] = (bytes: bytes, mimeType: mimeType, owner: owner);
    return 'https://files.example/${Uri.encodeComponent(path)}?token=x';
  }

  @override
  Future<bool> removeFile(String path) async {
    files.remove(path);
    return true;
  }

  @override
  Future<({Map<String, dynamic> data, String version})?> readDocument(
          String path) async =>
      docs[path];
  @override
  Future<void> createDocument(String path, Map<String, Object?> data) async =>
      _put(path, data);
  @override
  Future<bool> updateDocument(String path, Map<String, Object?> data,
      {String? ifUnchangedSince}) async {
    final old = docs[path];
    if (old == null ||
        (ifUnchangedSince != null && old.version != ifUnchangedSince)) {
      return false;
    }
    _put(path, {...old.data, ...data});
    return true;
  }

  @override
  Future<List<Trip>?> getTrips() async => trips.values.toList();
  @override
  Future<List<Activity>?> getActivities(String tripId) async =>
      [...activities.values.where((x) => x.tripId == tripId)];
  @override
  Future<List<Stay>?> getStays(String tripId) async =>
      [...stays.values.where((x) => x.tripId == tripId)];
  @override
  Future<List<Flight>?> getFlights(String tripId) async =>
      [...flights.values.where((x) => x.tripId == tripId)];
  @override
  Future<({bool found, TripGroup? group})?> getTripGroup(String id) async =>
      null;
  @override
  Future<List<Activity>?> getGroupActivities(String groupId) async => [];
  @override
  Future<List<Stay>?> getGroupStays(String groupId) async => [];
  @override
  Future<List<Flight>?> getGroupFlights(String groupId) async =>
      [_flight('77', 'other', groupId: 'g1', owner: 'other')];

  @override
  Future<bool> saveTrip(Trip trip) async {
    if (canSave) trips[trip.id] = trip;
    return canSave;
  }

  @override
  Future<bool> saveFlight(Flight flight) async {
    if (canSave) flights[flight.id] = flight;
    return canSave;
  }

  @override
  Future<bool> saveStay(Stay stay) async {
    if (canSave) stays[stay.id] = stay;
    return canSave;
  }

  @override
  Future<bool> saveActivity(Activity act) async {
    if (canSave) activities[act.id] = act;
    return canSave;
  }

  @override
  Future<Map<String, dynamic>?> lookupPersonalAccessToken(String raw) async =>
      {'userId': raw.split('_').last, 'userEmail': ''};
}

void main() {
  late _Store store;
  late TrippyMcpServer server;
  late HttpServer http;
  late HttpClient client;
  late Map<String, Uint8List> web;

  setUp(() async {
    HttpOverrides.global = null;
    client = HttpClient();
    store = _Store();
    web = {};
    server = TrippyMcpServer(
      service: TrippyMcpService(
        projectId: 'demo',
        isHttpMode: true,
        firestore: store,
        publicUrl: 'https://mcp.example',
        download: (address) async =>
            web['$address'] ?? (throw const FileProblem('Not there.')),
      ),
    );
    http = await server.startHttpServer(port: 0);
  });

  tearDown(() async {
    client.close(force: true);
    await server.stop();
  });

  Future<({int status, Map<String, dynamic> body})> send(
      String method, String path, List<int> body,
      {String? user, String? type}) async {
    final req = await client.openUrl(
        method, Uri.parse('http://127.0.0.1:${http.port}$path'));
    if (user != null) {
      req.headers.set('authorization', 'Bearer trippy_pat_$user');
    }
    if (type != null) req.headers.set('content-type', type);
    req.contentLength = body.length;
    req.add(body);
    final resp = await req.close();
    return (
      status: resp.statusCode,
      body: jsonDecode(await utf8.decoder.bind(resp).join())
          as Map<String, dynamic>,
    );
  }

  Future<Map<String, dynamic>> tool(String name, Map<String, Object?> args,
      {String user = 'ann'}) async {
    final r = await send(
      'POST',
      '/mcp',
      utf8.encode(jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': {'name': name, 'arguments': args},
      })),
      user: user,
    );
    return r.body['result'] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> upload(Map<String, Object?> args,
          {String user = 'ann'}) =>
      tool('trippy_upload_attachment', {'tripId': 't1', ...args}, user: user);

  Matcher refused(String why) => isA<Map<String, dynamic>>()
      .having((r) => r['isError'], 'isError', true)
      .having((r) => '${r['content']}', 'text', contains(why));

  group('trippy_upload_attachment', () {
    test('adds a QR code to a flight, with label, type and pin', () async {
      final result = await upload({
        'targetType': 'flight',
        'targetId': '1',
        'data': 'data:image/png;base64,$png',
        'fileName': 'qr code',
        'label': 'Gate | QR',
        'category': 'boarding_pass',
        'isPinned': true,
      });
      expect(result['isError'], isNull, reason: '$result');
      final MapEntry(:key, :value) = store.files.entries.single;
      expect(key, matches(r'^trips/t1/attachments/\d+_qr_code\.png$'));
      expect(value.bytes, pngBytes);
      expect(value.mimeType, 'image/png');
      expect(value.owner, 'ann');
      expect((result['data'] as Map)['sha256'], '${sha256.convert(pngBytes)}');

      final flight = store.flights['1']!;
      expect(flight.attachments.single, startsWith('Gate QR|https://files.'));
      expect(flight.lastModifiedSource, 'mcp');
      expect(
        flight.attachmentMeta.of(flight.attachments.single),
        const AttachmentMeta(
          category: AttachmentCategory.boardingPass,
          isPinned: true,
          mimeType: 'image/png',
        ),
      );
    });

    test('works for stays, activities and the trip', () async {
      for (final (type, id) in [
        ('stay', 's1'),
        ('activity', 'a1'),
        ('trip', null),
      ]) {
        final result = await upload(
            {'targetType': type, 'targetId': id, 'data': png});
        expect(result['isError'], isNull, reason: '$result');
      }
      expect(store.stays['s1']!.attachments, hasLength(1));
      expect(store.activities['a1']!.attachments, hasLength(1));
      expect(store.trips['t1']!.attachments, hasLength(1));
    });

    test('downloads from an address, also one that ChatGPT passes', () async {
      web['https://a.example/x/pass.pdf?s=1'] = pdfBytes;
      await upload({
        'targetType': 'stay',
        'targetName': 'casa',
        'fileUrl': 'https://a.example/x/pass.pdf?s=1',
      });
      await upload({
        'targetType': 'stay',
        'targetName': 'casa',
        'file': {
          'download_url': 'https://a.example/x/pass.pdf?s=1',
          'file_id': 'f',
          'file_name': 'Voucher.pdf',
        },
      });
      expect(store.files.keys,
          [endsWith('_pass.pdf'), endsWith('_Voucher.pdf')]);
      expect(store.stays['s1']!.attachments, hasLength(2));
    });

    test('says what is wrong and adds nothing', () async {
      const stay = {'targetType': 'stay', 'targetId': 's1'};
      expect(await upload(stay), refused('exactly one way'));
      expect(await upload({...stay, 'data': png, 'fileUrl': 'https://a'}),
          refused('exactly one way'));
      expect(await upload({...stay, 'data': 'no!'}), refused('valid base64'));
      expect(await upload({...stay, 'fileUrl': 'https://a.example/none'}),
          refused('Not there'));
      expect(
          await upload({'targetType': 'flight', 'targetName': 'TAP', 'data': png}),
          refused('Several flights fit'));
      expect(await upload({'targetType': 'flight', 'data': png}),
          refused('Flight not found'));
      expect(store.files, isEmpty);

      store.canStore = false;
      expect(await upload({...stay, 'data': png}), refused('not be stored'));
      store
        ..canStore = true
        ..canSave = false;
      expect(await upload({...stay, 'data': png}), refused('not be added'));
      expect(store.files, isEmpty, reason: 'the unused file is removed');
      expect(store.stays['s1']!.attachments, isEmpty);
    });

    test('needs a user who can change the trip', () async {
      const args = {'targetType': 'stay', 'targetId': 's1', 'data': png};
      expect(await upload(args, user: 'vic'), refused('Viewer'));
      expect(await upload(args, user: 'ben'), refused('not found'));
      expect(store.files, isEmpty);

      final sample = await TrippyMcpService().executeTool(
          'trippy_upload_attachment', {'targetType': 'trip', 'data': png});
      expect(sample, refused('sample trip'));
    });

    test("another party's group flight keeps it in the own details", () async {
      final args = {
        'tripId': 't2',
        'targetType': 'flight',
        'targetId': '77',
        'data': png,
      };
      final first = await upload(args);
      expect(first['isError'], isNull, reason: '$first');
      expect('${first['data']}', contains('private details'));
      await upload(args);
      final details = GroupPartyDetails.fromMap(
          store.docs['trip_groups/g1/flights/77/party_details/t2']!.data);
      expect(details.attachments, hasLength(2));
      expect(details.isSharedWithGroup, isFalse);
      expect(details.partyDisplayName, 'Party of ann');
      expect(details.itemType, GroupItemType.flight);
    });
  });

  group('trippy_create_upload_link', () {
    Future<String> link([Map<String, Object?> more = const {}]) async {
      final result = await tool('trippy_create_upload_link', {
        'tripId': 't1',
        'targetType': 'activity',
        'targetName': 'museum',
        ...more,
      });
      expect(result['isError'], isNull, reason: '$result');
      final url = (result['data'] as Map)['uploadUrl'] as String;
      expect(url, startsWith('https://mcp.example/upload/'));
      return Uri.parse(url).path;
    }

    test('takes one file, larger than a tool call can be', () async {
      final big = Uint8List.fromList(
          [...pdfBytes, ...List.filled(6 * 1024 * 1024, 32)]);
      final path = await link({'label': 'Ticket', 'category': 'ticket'});
      expect('${store.docs}', isNot(contains(path.split('/')[2])));

      final r = await send('PUT', '${path}my%20ticket.pdf', big);
      expect(r.status, 200, reason: '${r.body}');
      expect(store.files.keys.single, endsWith('_my_ticket.pdf'));
      expect(store.files.values.single.bytes.length, big.length);
      expect(store.files.values.single.owner, 'ann');
      expect(store.activities['a1']!.attachments.single, startsWith('Ticket|'));

      expect((await send('PUT', '${path}x.pdf', pdfBytes)).status, 410);
      expect(store.files, hasLength(1));
    });

    test('is used only once by uploads at the same time', () async {
      final path = await link();
      final all = await Future.wait(
          [for (var i = 0; i < 5; i++) send('PUT', '$path$i.png', pngBytes)]);
      expect(all.where((r) => r.status == 200), hasLength(1));
      expect(store.activities['a1']!.attachments, hasLength(1));
    });

    test('can be tried again after a bad file', () async {
      final path = await link();
      final form = await send('POST', path, pngBytes,
          type: 'multipart/form-data; boundary=x');
      expect(form.status, 415);
      final page = await send('PUT', path, utf8.encode('<html>Sign in</html>'));
      expect(page.status, 422);
      expect('${page.body}', contains('web page'));
      final large = await send('PUT', path, Uint8List(maxFileBytes + 1));
      expect(large.status, 413);
      expect((await send('PUT', path, pngBytes)).status, 200);
    });

    test('ends, and ends with the access of the user', () async {
      expect((await send('PUT', '/upload/guess/a.png', pngBytes)).status, 410);
      expect((await send('PUT', '/upload/', pngBytes)).status, 410);
      final large = Uint8List(6 * 1024 * 1024);
      expect((await send('PUT', '/upload/guess/a', large)).status, 410);

      var path = await link();
      final key = store.docs.keys.single;
      store._put(key, {
        ...store.docs[key]!.data,
        'expiresAt': DateTime.now().toUtc().toIso8601String(),
      });
      expect((await send('PUT', path, pngBytes)).status, 410);

      path = await link();
      store.trips['t1'] = _trip('t1', owner: 'ben');
      expect((await send('PUT', path, pngBytes)).status, 422);
      expect(store.files, isEmpty);
    });

    test('a Viewer gets none', () async {
      expect(
        await tool('trippy_create_upload_link',
            {'tripId': 't1', 'targetType': 'trip'},
            user: 'vic'),
        refused('Viewer'),
      );
    });
  });

  test('a tool call that is too large says what to do instead', () async {
    final r = await send(
        'POST', '/mcp', List.filled(5 * 1024 * 1024, 32), user: 'ann');
    expect(r.status, 413);
    expect('${r.body}', contains('trippy_create_upload_link'));
  });

  test('trippy_add_link reaches the trip itself', () async {
    final result = await tool('trippy_add_link',
        {'tripId': 't1', 'targetType': 'trip', 'url': 'https://a.example'});
    expect(result['isError'], isNull, reason: '$result');
    expect(store.trips['t1']!.links, ['https://a.example']);
  });

  group('Checking files', () {
    Matcher problem(String text) => throwsA(
        isA<FileProblem>().having((e) => e.text, 'text', contains(text)));
    Uint8List text(String s) => Uint8List.fromList(utf8.encode(s));

    test('the content decides the ending of the name', () {
      expect(checkFile(pngBytes, name: '../a/photo.jpg').name, 'photo.jpg.png');
      expect(checkFile(pdfBytes, name: 'Pass.PDF').name, 'Pass.PDF');
      expect(checkFile(pdfBytes).name, 'file.pdf');
      expect(checkFile(text('BEGIN:VCALENDAR'), name: 'a.ics'),
          isA<CheckedFile>().having((f) => f.mimeType, 'type',
              'application/octet-stream'));
      expect(checkFile(pdfBytes, name: '${'x' * 300}.pdf').name.length, 84);
    });

    test('refuses what the app could not show', () {
      expect(() => checkFile(Uint8List(0)), problem('empty'));
      expect(() => checkFile(Uint8List(maxFileBytes)), problem('25 MB'));
      expect(() => checkFile(text('<?xml version="1.0"?><svg>')),
          problem('PNG'));
      expect(() => checkFile(text('not a picture'), name: 'qr.png'),
          problem('not a valid .png'));
    });

    test('notices data that was copied wrongly', () {
      final wrong = Uint8List.fromList(pngBytes)..[45] ^= 1;
      expect(() => checkFile(wrong, wasWritten: true), problem('damaged'));
      final cut = Uint8List.sublistView(pngBytes, 0, 50);
      expect(() => checkFile(cut, wasWritten: true), problem('damaged'));
      final cutPdf = Uint8List.sublistView(pdfBytes, 0, 12);
      expect(() => checkFile(cutPdf, wasWritten: true), problem('damaged'));
      expect(checkFile(pngBytes, wasWritten: true).name, 'file.png');
    });

    test('downloads only from public https addresses', () async {
      for (final inside in [
        'http://example.com/a.pdf',
        'https://127.0.0.1/a.pdf',
        'https://169.254.169.254/token',
        'https://localhost/a.pdf',
      ]) {
        await expectLater(downloadPublicFile(Uri.parse(inside)),
            throwsA(isA<FileProblem>()), reason: inside);
      }
    });
  });
}
