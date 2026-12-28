import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/mcp/group_store.dart';
import 'package:trippy/mcp/picture_data.dart';
import 'package:trippy/mcp/travel_document_endpoint.dart';
import 'package:trippy/mcp/travel_document_store.dart';
import 'package:trippy/mcp/trippy_mcp_server.dart';
import 'package:trippy/models/models.dart';

import '../helpers/memory_firestore.dart';

final pdf = Uint8List.fromList(utf8.encode('%PDF-1.4 passport of jo %%EOF'));

void main() {
  late MemoryFirestore db;
  late DateTime now;

  TravelDocumentStore as(String user) => TravelDocumentStore(
      GroupStore(db, userId: user, now: () => now),
      isGuest: user == 'guest');

  // Sam owns the group, Ana helps, Ex helped once. Kim owns a coordinated trip
  // on which Jo is a Viewer and Leo has not joined. Pat has another trip.
  void putTrip({DateTime? end, Map<String, String>? members}) {
    final all = members ??
        {'kim': 'owner', 'sam': 'editor', 'ana': 'editor', 'ex': 'editor', 'jo': 'viewer'};
    db.put('trips/t1', {
      'id': 't1', 'title': 'Mekong', 'destination': 'Bangkok', //
      'startDate': '2027-11-06T00:00:00.000',
      'endDate': (end ?? DateTime(2027, 11, 20)).toIso8601String(),
      'ownerId': 'kim', 'inviteCode': 'X', 'members': all,
      'memberIds': all.keys.toList(), 'isCoordinated': true, 'groupId': 'g1',
      'coordinatorIds': ['sam', 'ana', 'ex'],
      'travelers': [
        {'id': 'tk', 'name': 'Kim'},
        {'id': 'tj', 'name': 'Jo'},
        {'id': 'tl', 'name': 'Leo'},
      ],
      'travelerUserIds': {
        'kim': 'tk',
        if (all.containsKey('jo')) 'jo': 'tj',
      },
      'createdAt': '2027-01-01T00:00:00.000',
      'updatedAt': '2027-01-01T00:00:00.000',
    });
  }

  setUp(() {
    db = MemoryFirestore();
    now = DateTime.utc(2027, 10, 1);
    putTrip();
    db.put('trip_groups/g1', {
      'id': 'g1', 'title': 'Mekong', 'destination': 'Bangkok', //
      'startDate': '2027-11-06T00:00:00.000',
      'endDate': '2027-11-20T00:00:00.000',
      'inviteCode': 'G', 'createdByUserId': 'sam', 'ownerUserId': 'sam',
      'memberUserIds': ['sam', 'ana', 'kim', 'jo', 'pat'],
      'coordinators': {
        'sam': {'name': 'Sam', 'joinedAt': '2027-01-01T00:00:00.000'},
        'ana': {'name': 'Ana', 'joinedAt': '2027-01-01T00:00:00.000'},
      },
      'partyTrips': <String, Object?>{},
      'createdAt': '2027-01-01T00:00:00.000',
      'updatedAt': '2027-01-01T00:00:00.000',
    });
  });

  Future<TravelDocument> josPassport({bool withFile = true}) async {
    final made = await as('jo').addPassport({
      'fullName': 'Joana Silva', 'nationality': 'US', 'issuingCountry': 'US', //
      'number': 'X12345678', 'birthDate': '1988-04-12',
      'validUntil': '2033-08-14',
    });
    return withFile
        ? as('jo').setFile(made.id, pdf, name: 'jo.pdf')
        : Future.value(made);
  }

  final isNotFound = throwsA(isA<DocumentNotFound>());

  test('a passport of an account is only for its user', () async {
    final made = await josPassport();
    expect(made.hasNumber && made.hasBirthDate && made.hasFile, isTrue);
    expect((await as('jo').secrets(made.id)).number, 'X12345678');
    expect((await as('jo').file(made.id)).bytes, pdf);
    for (final other in ['kim', 'sam', 'ana', 'pat', 'guest']) {
      expect(as(other).secrets(made.id), isNotFound, reason: other);
      expect(as(other).file(made.id), isNotFound, reason: other);
      expect(as(other).change(made.id, {'title': 'x'}), isNotFound);
      expect(as(other).delete(made.id, inTrips: true), isNotFound);
      expect(as(other).use(made.id, 't1', travelerId: 'tj'),
          throwsA(isA<ToolProblem>()));
    }
    // What the app reads has neither number nor birth date nor file path
    final seen = jsonEncode(db.docs['users/jo/passports/${made.id}']!.data);
    for (final secret in ['X12345678', '1988', 'travel_documents/']) {
      expect(seen, isNot(contains(secret)));
    }
    expect(as('guest').addPassport({}), throwsA(isA<ToolProblem>()));
  });

  test('in a trip, its Editors and the traveler can open it', () async {
    final made = await josPassport();
    final used = await as('jo').use(made.id, 't1');
    expect(used.travelerId, 'tj');
    expect(used.isForWholeTrip, isTrue);
    expect(used.knownUserIds, containsAll(['kim', 'sam', 'ana', 'jo']));
    for (final user in ['jo', 'kim', 'sam', 'ana']) {
      expect((await as(user).secrets(used.id)).number, 'X12345678');
      expect((await as(user).file(used.id)).bytes, pdf);
    }
    // Ex is still on the trip, but does not coordinate the group any more
    for (final user in ['ex', 'pat', 'guest']) {
      expect(as(user).secrets(used.id), isNotFound, reason: user);
      expect(as(user).file(used.id), isNotFound, reason: user);
      expect(as(user).delete(used.id), isNotFound, reason: user);
    }
    // The file is a copy of its own
    expect(db.files, hasLength(2));

    putTrip(members: {'kim': 'owner', 'sam': 'editor'});
    expect(as('ana').file(used.id), isNotFound);
    expect(as('jo').file(used.id), isNotFound);
    await as('jo').tidy('t1');
    expect(db.docs.keys.where((k) => k.contains('travel_documents/')), isEmpty);
    expect(db.files, hasLength(1));
    expect((await as('jo').passports()), hasLength(1));
  });

  test('a Viewer has only their own documents', () async {
    final kims = await as('sam').addToTrip(
        't1', TravelDocumentKind.passport, {'number': 'K1'},
        travelerId: 'tk');
    final leos = await as('ana').addToTrip(
        't1', TravelDocumentKind.visa, {'countries': ['Vietnam']},
        travelerId: 'tl');
    expect(as('jo').secrets(kims.id), isNotFound);
    expect(as('jo').delete(leos.id), isNotFound);
    expect(as('jo').addToTrip('t1', TravelDocumentKind.visa, {}, travelerId: 'tl'),
        throwsA(isA<ToolProblem>()));
    final own = await as('jo').addToTrip('t1', TravelDocumentKind.visa, {
      'countries': ['KH'],
      'validUntil': '2027-12-01',
      // Not part of a visa
      'number': 'SECRET',
    });
    expect(own.travelerId, 'tj');
    expect(own.hasNumber, isFalse);
    expect([for (final d in await as('jo').ofTrip(await as('jo').tripOf('t1'))) d.id],
        [own.id]);
    await as('jo').delete(own.id);
    expect(as('sam').addToTrip('t1', TravelDocumentKind.visa, {}),
        throwsA(isA<ToolProblem>().having((p) => p.text, 'text',
            allOf(contains('Kim (tk)'), contains('Leo (tl)')))));
    expect(as('pat').addToTrip('t1', TravelDocumentKind.visa, {}),
        throwsA(isA<ToolProblem>()));
  });

  test('two passports, each for its countries', () async {
    final us = await josPassport();
    final pt = await as('jo').addPassport({'nationality': 'Portugal'});
    await as('jo').use(us.id, 't1');
    await as('jo').use(pt.id, 't1', countries: ['TH']);
    Future<Map<String?, List<String>>> used() async => {
          for (final d in await as('jo').ofTrip(await as('jo').tripOf('t1')))
            d.nationality: [...d.countries, if (d.isForWholeTrip) '*'],
        };
    expect(await used(), {'US': ['*'], 'PT': ['TH']});
    await as('jo').use(us.id, 't1', countries: ['TH']);
    expect(await used(), {'US': ['TH', '*']});
    await as('jo').use(pt.id, 't1');
    expect(await used(), {'PT': ['*']});

    // One that only the trip has is not lost when another is chosen
    final only = await as('jo')
        .addToTrip('t1', TravelDocumentKind.passport, {'nationality': 'BR'});
    await as('jo').use(pt.id, 't1');
    expect(await used(), {'PT': ['*'], 'BR': <String>[]});
    await as('jo').use(only.id, 't1', countries: ['VN']);
    expect(await used(), {'PT': ['*'], 'BR': ['VN']});
  });

  test('replacing and removing reaches trips that are not over', () async {
    final made = await josPassport();
    final used = await as('jo').use(made.id, 't1');
    expect((await as('jo').usesOf(made.id)).single.trip.title, 'Mekong');
    await as('jo').change(made.id, {'number': 'NEW1'});
    expect((await as('sam').secrets(used.id)).number, 'X12345678');
    final next = Uint8List.fromList([...pdf, 10]);
    await as('jo').change(made.id, {'number': 'NEW2'}, inTrips: true);
    await as('jo').setFile(made.id, next, name: 'new.pdf', inTrips: true);
    expect((await as('sam').secrets(used.id)).number, 'NEW2');
    expect((await as('sam').file(used.id)).bytes, next);
    expect(db.files, hasLength(2));

    now = DateTime.utc(2027, 11, 23);
    expect(await as('jo').usesOf(made.id), isEmpty);
    await as('jo').change(made.id, {'number': 'NEW3'}, inTrips: true);
    expect((await as('sam').secrets(used.id)).number, 'NEW2');
    now = DateTime.utc(2027, 10, 1);

    await as('jo').delete(made.id);
    expect((await as('sam').secrets(used.id)).number, 'NEW2');
    // Taken back from the trip itself, as a Viewer
    await as('jo').delete(used.id);
    expect(db.files, isEmpty);
    expect(db.docs.keys.where((k) => k.startsWith('travel_document_sec')),
        isEmpty);
  });

  test('passports go 30 days after the trip, as its dates are then', () async {
    final made = await josPassport();
    await as('jo').use(made.id, 't1');
    final visa = await as('jo')
        .addToTrip('t1', TravelDocumentKind.visa, {'countries': ['VN']});
    // The last day is over everywhere twelve hours later
    now = DateTime.utc(2027, 12, 21, 11);
    expect((await as('daily').tidyAll(onlyReport: false)).removed, isEmpty);
    now = DateTime.utc(2027, 12, 21, 13);
    putTrip(end: DateTime(2027, 11, 25));
    expect((await as('daily').tidyAll()).removed, isEmpty);
    putTrip();
    expect((await as('daily').tidyAll()).removed['t1'], hasLength(1));
    expect(db.files, hasLength(2), reason: 'it only reported');
    await as('daily').tidyAll(onlyReport: false);
    expect([for (final d in await as('sam').ofTrip(await as('sam').tripOf('t1'))) d.id],
        [visa.id]);
    expect((await as('jo').file(made.id)).bytes, pdf);
    db.docs.remove('trips/t1');
    expect((await as('daily').tidyAll(onlyReport: false)).removed['t1'], [visa.id]);
    expect((await as('daily').tidyAll()).removed, isEmpty);
  });

  test('a trip that fails does not keep the documents of others', () async {
    final visa = await as('jo')
        .addToTrip('t1', TravelDocumentKind.visa, {'countries': ['VN']});
    db.docs.remove('trips/t1');
    // Cannot be read as a trip
    db.put('trips/a0', {'id': 'a0'});
    db.put('travel_document_secrets/x', {'tripId': 'a0'});
    final done = await as('daily').tidyAll(onlyReport: false);
    expect(done.removed, {
      't1': [visa.id]
    });
    expect(done.failed, ['a0']);
  });

  test('deleting an account takes its documents out of every trip', () async {
    final made = await josPassport();
    await as('jo').use(made.id, 't1');
    await as('sam').addToTrip('t1', TravelDocumentKind.visa, {},
        travelerId: 'tj');
    final kims = await as('kim')
        .addToTrip('t1', TravelDocumentKind.visa, {}, travelerId: 'tk');
    await as('jo').removeAccount();
    expect(await as('jo').passports(), isEmpty);
    expect(db.files, isEmpty);
    expect(db.docs.keys.where((k) => k.startsWith('travel_document_secrets')),
        ['travel_document_secrets/${kims.id}']);
  });

  test('what is wrong is refused, without repeating it', () async {
    for (final fields in <DocumentFields>[
      {'number': 'S' * 51},
      {'number': 5},
      {'birthDate': 'SECRET'},
      {'validUntil': '2027-02-31'},
      {'nationality': 'Atlantis'},
      {'issuedOn': '2028-01-01', 'validUntil': '2027-01-01'},
    ]) {
      await expectLater(
          as('jo').addPassport(fields),
          throwsA(isA<ToolProblem>()
              .having((p) => p.text, 'text', isNot(contains('SECRET')))),
          reason: '$fields');
    }
    final made = await josPassport(withFile: false);
    for (final bytes in ['<html>', 'GIF89a', 'text', '']) {
      await expectLater(as('jo').setFile(made.id, utf8.encode(bytes)),
          throwsA(isA<ToolProblem>()),
          reason: bytes);
    }
    expect(db.files, isEmpty);
    // If a file cannot be removed, nothing says that it is gone
    await as('jo').setFile(made.id, pdf);
    db.areFilesFailing = true;
    await expectLater(as('jo').delete(made.id), throwsA(anything));
    expect(await as('jo').passports(), hasLength(1));
  });

  test('an old attachment moves, and its link stops working', () async {
    final link = db.linkFor('trips/t1/attachments/1_passport.pdf');
    db.files['trips/t1/attachments/1_passport.pdf'] = pdf;
    db.put('trips/t1/stays/s1', {
      'attachments': ['Passport|$link', 'https://a.b/c.pdf'],
      'attachmentMeta': {
        AttachmentMeta.keyFor(link): {'category': 'id_passport'},
      },
    });
    Future<TravelDocument> move(String user, [String? entry, String id = 's1']) =>
        as(user).moveAttachment('t1',
            targetType: 'stay',
            targetId: id,
            attachment: entry ?? 'Passport|$link',
            kind: TravelDocumentKind.passport,
            travelerId: 'tl');
    await expectLater(move('jo'), throwsA(isA<ToolProblem>()));
    await expectLater(move('ex'), throwsA(isA<ToolProblem>()));
    await expectLater(move('sam', 'other'), isNotFound);
    await expectLater(move('sam', 'https://a.b/c.pdf'), throwsA(isA<ToolProblem>()));
    await expectLater(move('sam', null, '../x'), isNotFound);
    final moved = await move('sam');
    expect((await as('kim').file(moved.id)).bytes, pdf);
    expect(db.files.keys.single, startsWith('travel_documents/'));
    expect(db.docs['trips/t1/stays/s1']!.data['attachments'],
        ['https://a.b/c.pdf']);
    expect(db.docs['trips/t1/stays/s1']!.data['attachmentMeta'], isEmpty);
  });

  group('Pictures', () {
    List<int> part(int marker, List<int> data) =>
        [0xff, marker, (data.length + 2) >> 8, (data.length + 2) & 255, ...data];
    final exif = [
      ...'Exif'.codeUnits, 0, 0, ...'II'.codeUnits, 42, 0, 8, 0, 0, 0, //
      1, 0, 0x12, 1, 3, 0, 1, 0, 0, 0, 6, 0, 0, 0, 0, 0, 0, 0,
      ...'GPS 38.7 N'.codeUnits,
    ];

    test('JPEG: only the turn stays', () {
      final picture = [
        ...part(0xdb, [1, 2, 3]), ...part(0xda, [9]), 1, 2, 0xff, 0, 3, //
        0xff, 0xd0, 4,
      ];
      final sent = Uint8List.fromList([
        0xff, 0xd8, ...part(0xe1, exif), ...part(0xfe, 'my phone'.codeUnits),
        ...picture, 0xff, 0xd9, ...'GPS motion'.codeUnits, //
      ]);
      final clean = withoutPictureData(sent, 'image/jpeg');
      final text = latin1.decode(clean);
      expect(text, isNot(contains('GPS')));
      expect(text, isNot(contains('phone')));
      expect(text, contains('Exif'));
      expect(clean.sublist(clean.length - picture.length - 2),
          [...picture, 0xff, 0xd9]);
      // Again finds the same turn
      expect(withoutPictureData(clean, 'image/jpeg'), clean);
      expect(clean[2 + 31 - 4 + 0], isNotNull);
      expect(() => withoutPictureData(sent.sublist(0, 9), 'image/jpeg'),
          throwsA(isA<UnreadablePicture>()));
    });

    List<int> be(int v, [int n = 4]) =>
        [for (var i = n - 1; i >= 0; i--) v >> (8 * i) & 255];

    test('PNG and WebP: without texts and Exif', () {
      List<int> chunk(String type, List<int> d) =>
          [...be(d.length), ...type.codeUnits, ...d, 0, 0, 0, 0];
      final png = Uint8List.fromList([
        0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, //
        ...chunk('IHDR', [1]), ...chunk('eXIf', exif),
        ...chunk('tEXt', 'GPS'.codeUnits), ...chunk('IDAT', [7]),
        ...chunk('IEND', []),
      ]);
      final text = latin1.decode(withoutPictureData(png, 'image/png'));
      expect(text, allOf(contains('IDAT'), isNot(contains('GPS'))));

      List<int> riff(String type, List<int> d) => [
            ...type.codeUnits, ...be(d.length).reversed, ...d, //
            if (d.length.isOdd) 0,
          ];
      final body = [
        ...riff('VP8X', [0x0c, 0, 0, 0, 1, 0, 0, 1, 0, 0]),
        ...riff('VP8 ', [5, 6, 7]), ...riff('EXIF', exif), //
      ];
      final webp = Uint8List.fromList([
        ...'RIFF'.codeUnits, ...be(body.length + 4).reversed,
        ...'WEBP'.codeUnits, ...body, //
      ]);
      final clean = withoutPictureData(webp, 'image/webp');
      expect(latin1.decode(clean), isNot(contains('GPS')));
      expect(clean[20], 0);
      expect(ByteData.sublistView(clean).getUint32(4, Endian.little),
          clean.length - 8);
    });

    test('HEIC: zeros where the data was, and nothing moves', () {
      List<int> box(String type, List<int> d) =>
          [...be(d.length + 8), ...type.codeUnits, ...d];
      List<int> info(int id, String type) =>
          box('infe', [2, 0, 0, 0, ...be(id, 2), 0, 0, ...type.codeUnits, 0]);
      Uint8List build(int exifAt, int pictureAt) => Uint8List.fromList([
            ...box('ftyp', 'heic'.codeUnits + be(0)),
            ...box('meta', [
              0, 0, 0, 0, //
              ...box('iinf',
                  [0, 0, 0, 0, 0, 2, ...info(1, 'hvc1'), ...info(2, 'Exif')]),
              ...box('iloc', [
                0, 0, 0, 0, 0x44, 0, ...be(2, 2), //
                ...be(1, 2), 0, 0, ...be(1, 2), ...be(pictureAt), ...be(3),
                ...be(2, 2), 0, 0, ...be(1, 2), ...be(exifAt),
                ...be(exif.length),
              ]),
            ]),
            ...box('mdat', [7, 8, 9, ...exif]),
          ]);
      final at = build(0, 0).length - exif.length - 3;
      final sent = build(at + 3, at);
      final clean = withoutPictureData(sent, 'image/heic');
      expect(clean.length, sent.length);
      expect(clean.sublist(0, at + 3), sent.sublist(0, at + 3));
      expect(clean.sublist(at + 3), everyElement(0));
    });
  });

  test('over the web, only with a sign-in, and never kept', () async {
    // Requests of tests do not leave the app otherwise
    HttpOverrides.global = null;
    final server = TrippyMcpServer(
        travelDocuments: TravelDocumentEndpoint(db, now: () => now));
    final at = (await server.startHttpServer(port: 0)).port;
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
    });
    Future<({int status, Uint8List body, HttpHeaders headers})> ask(
        String method, String path, String? user,
        [Object? body]) async {
      final r = await client.open(method, 'localhost', at, path);
      if (user != null) r.headers.set('authorization', 'Bearer id-$user');
      r.headers.set('x-file-name', Uri.encodeComponent('Jo ü.pdf'));
      if (body != null) r.add(body is List<int> ? body : utf8.encode(jsonEncode(body)));
      final a = await r.close();
      final all = await a.fold(<int>[], (x, y) => [...x, ...y]);
      return (status: a.statusCode, body: Uint8List.fromList(all), headers: a.headers);
    }

    final made = await ask('POST', '/travel-documents', 'jo', {
      'action': 'addPassport',
      'fields': {'number': 'X9', 'nationality': 'US'},
    });
    expect(made.status, 200);
    expect(utf8.decode(made.body), isNot(contains('X9')));
    final id = jsonDecode(utf8.decode(made.body))['document']['id'];
    expect((await ask('PUT', '/travel-documents/$id/file', 'jo', pdf)).status, 200);
    final file = await ask('GET', '/travel-documents/$id/file', 'jo');
    expect(file.body, pdf);
    expect(file.headers.value('cache-control'), 'no-store');
    expect(jsonDecode(utf8.decode((await ask('GET', '/travel-documents/$id', 'jo')).body)),
        {'number': 'X9'});
    for (final user in ['kim', 'sam']) {
      expect((await ask('GET', '/travel-documents/$id', user)).status, 404);
      expect((await ask('GET', '/travel-documents/$id/file', user)).status, 404);
      expect((await ask('PUT', '/travel-documents/$id/file', user, pdf)).status, 404);
    }
    expect((await ask('GET', '/travel-documents/$id', null)).status, 401);
    expect((await ask('POST', '/travel-documents', 'jo', {'action': 'x'})).status, 422);
    expect((await ask('POST', '/travel-documents', 'jo', {'action': 'change'})).status, 400);
    expect((await ask('POST', '/travel-documents', 'jo', [1])).status, 400);
    expect((await ask('GET', '/travel-documents/a%2F..%2Fb', 'jo')).status, 404);
  });
}
