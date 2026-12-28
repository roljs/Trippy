import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/mcp/access_requests.dart';
import 'package:trippy/mcp/trippy_mcp_models.dart';
import 'package:trippy/mcp/trippy_mcp_service.dart';
import 'package:trippy/models/models.dart';

import '../helpers/memory_firestore.dart';

final _pdf = Uint8List.fromList(utf8.encode('%PDF-1.4 a passport %%EOF'));

/// Sam and Ana coordinate the group of Kim's trip, on which Jo is a Viewer and
/// Leo has not joined. Pat's trip is in the group too, but not coordinated.
/// Ex left the group. Zoe is nobody here.
void main() {
  late MemoryFirestore db;

  Map<String, Object?> trip(String id, String owner,
          {required Map<String, String> members,
          required Map<String, String> travelers,
          Map<String, String> joined = const {},
          bool coordinated = true}) =>
      {
        'id': id, 'title': 'Mekong', 'destination': 'Hanoi, Vietnam', //
        'startDate': '2027-11-06T00:00:00.000',
        'endDate': '2027-11-08T00:00:00.000',
        'ownerId': owner, 'inviteCode': 'X-$id', 'members': members,
        'memberIds': members.keys.toList(), 'isCoordinated': coordinated,
        'groupId': 'g1',
        'coordinatorIds': coordinated ? ['sam', 'ana', 'ex'] : <String>[],
        'dayCountries': {
          '2027-11-06': ['TH'],
          '2027-11-07': ['VN'],
          '2027-11-08': ['VN'],
        },
        'travelers': [
          for (final t in travelers.entries) {'id': t.key, 'name': t.value},
        ],
        'travelerUserIds': joined,
        'createdAt': '2027-01-01T00:00:00.000',
        'updatedAt': '2027-01-01T00:00:00.000',
      };

  setUp(() {
    db = MemoryFirestore()
      ..accounts.addAll({
        for (final id in ['sam', 'ana', 'kim', 'jo', 'pat', 'ex', 'zoe'])
          id: (name: id, isGuest: false),
        'guest': (name: null, isGuest: true),
      });
    db.put(
        'trips/t1',
        trip('t1', 'kim', members: {
          'kim': 'owner', 'sam': 'editor', 'ana': 'editor', //
          'ex': 'editor', 'jo': 'viewer',
        }, travelers: {
          'tk': 'Kim', 'tj': 'Jo', 'tl': 'Leo', //
        }, joined: {
          'kim': 'tk',
          'jo': 'tj',
        }));
    db.put(
        'trips/t2',
        trip('t2', 'pat',
            members: {'pat': 'owner'},
            travelers: {'tp': 'Pat'},
            joined: {'pat': 'tp'},
            coordinated: false));
    db.put(
        'trips/t3',
        {
          ...trip('t3', 'jo',
              members: {'jo': 'owner'},
              travelers: {'tj': 'Jo'},
              joined: {'jo': 'tj'},
              coordinated: false),
          'groupId': null,
        });
    Map<String, Object?> party(String id, String name, List<String> members) => {
          'tripId': id, 'displayName': name, 'colorHex': '#2563EB', //
          'memberIds': members, 'joinedAt': '2027-01-01T00:00:00.000',
        };
    db.put('trip_groups/g1', {
      'id': 'g1', 'title': 'Mekong', 'destination': 'Hanoi', //
      'startDate': '2027-11-06T00:00:00.000',
      'endDate': '2027-11-08T00:00:00.000',
      'inviteCode': 'G', 'createdByUserId': 'sam', 'ownerUserId': 'sam',
      'mode': 'coordinated',
      'memberUserIds': ['sam', 'ana', 'kim', 'jo', 'pat'],
      'coordinators': {
        'sam': {'name': 'Sam', 'joinedAt': '2027-01-01T00:00:00.000'},
        'ana': {'name': 'Ana', 'joinedAt': '2027-01-01T00:00:00.000'},
      },
      'partyTrips': {
        't1': party('t1', 'Kim, Jo & Leo', ['kim', 'sam', 'ana', 'ex', 'jo']),
        't2': party('t2', 'Pat', ['pat']),
      },
      'createdAt': '2027-01-01T00:00:00.000',
      'updatedAt': '2027-01-01T00:00:00.000',
    });
  });

  TrippyMcpService as(String user, {bool canChange = true}) =>
      TrippyMcpService(
          firestore: db, isHttpMode: true, publicUrl: 'https://trippy.test')
        ..signInAssistant(user, canChange: canChange);

  /// Everything that any answer said, to look for what it must not say
  final said = <String>[];
  setUp(said.clear);
  tearDown(() {
    for (final text in said) {
      for (final secret in [
        'X1234567', '1988-04-12', '1988', 'Joana', 'travel_documents/', //
        'secret.pdf',
      ]) {
        expect(text, isNot(contains(secret)));
      }
    }
  });

  Future<Map<String, dynamic>> raw(
      String user, String tool, Map<String, dynamic> args,
      {bool canChange = true}) async {
    final result =
        await as(user, canChange: canChange).executeTool('trippy_$tool', args);
    said.add(jsonEncode(result));
    return result;
  }

  Future<Map<String, dynamic>> call(
      String user, String tool, Map<String, dynamic> args) async {
    final result = await raw(user, tool, args);
    expect(result['isError'], isNot(true), reason: '${result['content']}');
    return jsonDecode(jsonEncode(result['data'])) as Map<String, dynamic>;
  }

  Future<String> refused(
      String user, String tool, Map<String, dynamic> args,
      {bool canChange = true}) async {
    final before = {for (final d in db.docs.entries) d.key: d.value.version};
    final result = await raw(user, tool, args, canChange: canChange);
    expect(result['isError'], true, reason: '$user $tool ${result['data']}');
    expect({for (final d in db.docs.entries) d.key: d.value.version}, before,
        reason: 'a refused call must change nothing');
    return ((result['content'] as List).single as Map)['text'] as String;
  }

  const details = {
    'kind': 'passport', 'fullName': 'Joana Silva', 'nationality': 'US', //
    'number': 'X1234567', 'birthDate': '1988-04-12',
    'validUntil': '2033-08-14',
  };

  Future<String> save(String user, Map<String, Object?> args) async =>
      ((await call(user, 'save_travel_document', args))['document']
          as Map)['documentId'] as String;

  List<TravelDocument> inTrip(String id) => [
        for (final d in db.docs.entries)
          if (d.key.startsWith('trips/$id/travel_documents/'))
            TravelDocument.fromMap(d.value.data),
      ];

  Map<String, dynamic> travelerOf(Map<String, dynamic> answer, String id) =>
      (answer['travelers'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((t) => t['travelerId'] == id);

  test('a passport goes to the account, seen by nobody else', () async {
    final id = await save('jo', details);
    expect(db.docs.keys, contains('users/jo/passports/$id'));
    final mine = await call('jo', 'list_travel_documents', {});
    expect((mine['passports'] as List).single, {
      'documentId': id, 'kind': 'passport', 'name': 'US passport', //
      'nationality': 'US', 'validUntil': '2033-08-14', 'hasNumber': true,
      'hasBirthDate': true, 'hasFile': false,
    });
    expect((await call('kim', 'list_travel_documents', {}))['passports'], isEmpty);
    for (final tool in ['save_travel_document', 'delete_travel_document']) {
      await refused('kim', tool, {'documentId': id, 'title': 'Mine'});
    }
    await refused('kim', 'use_passport', {'documentId': id, 'tripId': 't1'});
    expect(await refused('guest', 'save_travel_document', details),
        contains('Sign in first'));
  });

  test('a coordinator adds a passport for somebody who has not joined',
      () async {
    final answer = await call('sam', 'save_travel_document',
        {...details, 'tripId': 't1', 'travelerId': 'tl', 'requestId': 'r1'});
    expect(answer['canOpen'], contains('the user'));
    expect(answer['canOpen'], containsAll(['Kim', 'Ana']));
    expect(inTrip('t1').single.travelerId, 'tl');
    expect(inTrip('t1').single.isByAssistant, isTrue);
    expect(db.docs.keys.where((k) => k.startsWith('users/')), isEmpty);
    // Repeated
    await call('sam', 'save_travel_document',
        {...details, 'tripId': 't1', 'travelerId': 'tl', 'requestId': 'r1'});
    expect(inTrip('t1'), hasLength(1));
    // A second one has to say where it is used
    final more = {
      'kind': 'passport', 'nationality': 'PT', //
      'tripId': 't1', 'travelerId': 'tl',
    };
    expect(await refused('sam', 'save_travel_document', more), contains('countries'));
    await call('sam', 'save_travel_document', {
      ...more,
      'countries': ['Thailand'],
    });
    final now = await call('sam', 'list_travel_documents', {'tripId': 't1'});
    expect(
        [
          for (final c in travelerOf(now, 'tl')['countries'] as List)
            ((c as Map)['documents'] as List).first['name'],
        ],
        ['Portugal passport', 'US passport']);
  });

  test('without a traveler, nothing is added', () async {
    final text =
        await refused('kim', 'save_travel_document', {...details, 'tripId': 't1'});
    for (final name in ['Kim (tk)', 'Jo (tj)', 'Leo (tl)']) {
      expect(text, contains(name));
    }
  });

  test('who may change and see documents of a trip', () async {
    final id = await save(
        'sam', {...details, 'tripId': 't1', 'travelerId': 'tl'});
    final add = {
      'kind': 'visa', 'tripId': 't1', 'travelerId': 'tj', //
      'countries': ['VN'],
    };
    for (final user in ['jo', 'pat', 'ex', 'zoe', 'guest']) {
      await refused(user, 'save_travel_document', add);
      await refused(user, 'save_travel_document', {'documentId': id, 'number': '1'});
      await refused(user, 'delete_travel_document', {'documentId': id});
      await refused(user, 'set_entry_rules', {
        'tripId': 't1', 'country': 'VN', 'source': 'x', //
        'visaNeeded': {'US': true},
      });
      await refused(user, 'create_upload_link',
          {'targetType': 'travel_document', 'targetId': id});
      await refused(user, 'upload_attachment', {
        'tripId': 't1', 'targetType': 'trip', 'category': 'visa', //
        'travelerId': 'tj', 'countries': ['VN'], 'data': base64Encode(_pdf),
      });
    }
    for (final user in ['pat', 'ex', 'zoe', 'guest']) {
      await refused(user, 'list_travel_documents', {'tripId': 't1'});
    }
    // The traveler sees only their own
    final jo = await call('jo', 'list_travel_documents', {'tripId': 't1'});
    expect((jo['travelers'] as List).single['travelerId'], 'tj');
    expect(jsonEncode(jo), isNot(contains(id)));
    // Kim, Sam and Ana can
    for (final user in ['kim', 'sam', 'ana']) {
      await call(user, 'save_travel_document', {'documentId': id, 'title': user});
    }
  });

  test('a connection that may only read', () async {
    final id = await save('kim', details);
    for (final (tool, args) in [
      ('save_travel_document', details),
      ('delete_travel_document', {'documentId': id}),
      ('use_passport', {'documentId': id, 'tripId': 't1'}),
      ('set_entry_rules', {'tripId': 't1', 'country': 'VN', 'source': 'x'}),
      (
        'create_upload_link',
        {'targetType': 'travel_document', 'targetId': id}
      ),
    ]) {
      expect(await refused('kim', tool, args, canChange: false),
          contains('not to change'));
    }
    final read = await raw('kim', 'list_travel_documents', {}, canChange: false);
    expect(read['isError'], isNot(true));
  });

  test('a visa with a file from an upload link', () async {
    expect(
        await refused('kim', 'save_travel_document',
            {'kind': 'visa', 'tripId': 't1', 'travelerId': 'tj'}),
        contains('Thailand'));
    final id = await save('kim', {
      'kind': 'visa', 'tripId': 't1', 'travelerId': 'tj', //
      'countries': ['Vietnam'], 'validUntil': '2027-12-31',
    });
    final link = await call('kim', 'create_upload_link',
        {'targetType': 'travel_document', 'targetId': id});
    expect(link['targetName'], 'Visa');
    final token = Uri.parse(link['uploadUrl'] as String).pathSegments[1];
    final service = TrippyMcpService(firestore: db, isHttpMode: true);
    final sent =
        await service.receiveUpload(token, _pdf, name: 'secret.pdf');
    said.add(jsonEncode(sent));
    expect(sent!['isError'], isNot(true), reason: '${sent['content']}');
    expect(inTrip('t1').single.hasFile, isTrue);
    expect(db.docs['trips/t1']!.data['attachments'], anyOf(isNull, isEmpty));
    // Once
    expect(await service.receiveUpload(token, _pdf), isNull);
  });

  test('files marked as passport or visa become travel documents', () async {
    await call('kim', 'upload_attachment', {
      'tripId': 't1', 'targetType': 'trip', 'category': 'id_passport', //
      'travelerId': 'tk', 'label': 'Passport Kim', 'fileName': 'secret.pdf',
      'fileUrl': null, 'data': base64Encode(_pdf),
    });
    expect(inTrip('t1').single.isPassport, isTrue);
    expect(inTrip('t1').single.hasFile, isTrue);
    expect(db.docs['trips/t1']!.data['attachments'], anyOf(isNull, isEmpty));
    // One whose details are there gets the file
    await save('kim', {
      'kind': 'visa', 'tripId': 't1', 'travelerId': 'tk', //
      'countries': ['VN'],
    });
    await call('kim', 'upload_attachment', {
      'tripId': 't1', 'targetType': 'trip', 'category': 'visa', //
      'travelerId': 'tk', 'data': base64Encode(_pdf),
    });
    expect(inTrip('t1'), hasLength(2));
    expect(inTrip('t1').every((d) => d.hasFile), isTrue);
  });

  test('others can open a passport only after the user confirmed', () async {
    final id = await save('kim', details);
    final answer = await call('kim', 'use_passport', {
      'documentId': id, 'tripId': 't1', 'travelerId': 'tk', //
      'countries': ['VN'],
    });
    expect(answer['isDone'], isFalse);
    expect(answer['message'], allOf(contains('Sam'), contains('Ana')));
    expect(inTrip('t1'), isEmpty);
    final token = (answer['link'] as String).split('/').last;
    final request = await AccessRequests(db).open(token, 'kim');
    expect(request!.toMap(), {
      'action': 'use_passport', 'groupId': 'g1', 'tripId': 't1', //
      'documentId': id, 'travelerId': 'tk', 'countries': ['VN'],
    });
    expect(await AccessRequests(db).open(token, 'sam'), isNull);
    // It is not one of the changes to access
    await refused('kim', 'manage_access',
        {'action': 'use_passport', 'tripId': 't1', 'documentId': id});
  });

  test('a passport on the user\'s own trip is used at once', () async {
    final us = await save('jo', details);
    final pt = await save('jo', {'kind': 'passport', 'nationality': 'PT'});
    await call('jo', 'use_passport', {'documentId': us, 'tripId': 't3'});
    final answer = await call('jo', 'use_passport', {
      'documentId': pt, 'tripId': 't3', 'countries': ['Thailand'], //
    });
    expect(answer['isDone'], isTrue);
    expect(answer['canOpen'], ['the user']);
    final used = {for (final d in inTrip('t3')) d.nationality: d};
    expect(used['PT']!.countries, ['TH']);
    expect(used['US']!.isForWholeTrip, isTrue);
    // Deleting it says where it still is
    final deleted = await call('jo', 'delete_travel_document', {'documentId': us});
    expect((deleted['stillIn'] as List).single['tripId'], 't3');
    expect(inTrip('t3'), hasLength(2));
    final both = await call(
        'jo', 'delete_travel_document', {'documentId': pt, 'alsoInTrips': true});
    expect(both['alsoDeletedFrom'], hasLength(1));
    expect(inTrip('t3'), hasLength(1));
  });

  test('rules of a country are marked until somebody confirms them', () async {
    final set = {
      'groupId': 'g1', 'country': 'Vietnam', 'source': 'https://visa.example', //
      'visaNeeded': {'US': true, 'Portugal': false},
      'passportValidMonths': 6, 'otherDocuments': ['Entry form'],
    };
    for (final user in ['kim', 'jo', 'pat', 'zoe']) {
      await refused(user, 'set_entry_rules', set);
    }
    await refused('sam', 'set_entry_rules', {...set}..remove('source'));
    await refused('sam', 'set_entry_rules', {...set, 'country': 'Vietnan'});
    await refused('sam', 'set_entry_rules', {
      ...set,
      'travelers': [
        {'travelerId': 'tk', 'visaNeeded': false},
      ],
    });
    await call('sam', 'set_entry_rules', set);
    EntryRule rule(String path) =>
        EntryRule.fromMap('VN', db.docs['$path/entry_rules/VN']!.data);
    expect(rule('trip_groups/g1').visa, {'US': true, 'PT': false});
    expect(rule('trip_groups/g1').toCheck.keys,
        unorderedEquals(['US', 'PT', 'validMonths', 'otherDocuments']));

    // Confirmed by a person, then set again: only what is new is marked
    db.put('trip_groups/g1/entry_rules/VN',
        rule('trip_groups/g1').copyWith(toCheck: {}).toMap());
    await call('sam', 'set_entry_rules', {
      ...set,
      'visaNeeded': {'US': true, 'PT': null, 'FR': false},
    });
    expect(rule('trip_groups/g1').visa, {'US': true, 'FR': false});
    expect(rule('trip_groups/g1').toCheck, {'FR': 'https://visa.example'});

    // An exception for one traveler
    await call('kim', 'set_entry_rules', {
      'tripId': 't1', 'country': 'VN', 'source': 'The user said it', //
      'travelers': [
        {'travelerId': 'tk', 'visaNeeded': false},
      ],
    });
    expect(rule('trips/t1').visaOfTraveler, {'tk': false});
    await call('kim', 'set_entry_rules', {
      'tripId': 't1', 'country': 'VN', 'source': 'The user said it', //
      'travelers': [
        {'travelerId': 'tk', 'visaNeeded': null},
      ],
    });
    expect(db.docs.keys, isNot(contains('trips/t1/entry_rules/VN')));
  });

  test('Logistics: who needs what', () async {
    // Quiet until the group uses documents
    Future<List<Object?>> kinds() async => [
          for (final t in (await call(
              'sam', 'get_logistics', {'groupId': 'g1'}))['trips'] as List)
            for (final m in (t as Map)['missing'] as List) (m as Map)['kind'],
        ];
    expect(await kinds(), isNot(contains('documents')));
    await call('sam', 'set_entry_rules', {
      'groupId': 'g1', 'country': 'VN', 'source': 'x', //
      'visaNeeded': {'US': true},
    });
    await save('sam', {...details, 'tripId': 't1', 'travelerId': 'tk'});
    expect(await kinds(), contains('documents'));

    final countries = await call(
        'sam', 'get_logistics', {'groupId': 'g1', 'view': 'countries'});
    expect((countries['documentsNotKnown'] as List).single['name'], 'Pat');
    final vietnam = (countries['countries'] as List).last as Map;
    expect(vietnam['country'], 'Vietnam');
    final kim = (vietnam['travelers'] as List).first as Map;
    // The passport has no file yet
    expect((kim['name'], kim['tripId'], kim['missing']), ('Kim', 't1', 2));
    expect([for (final d in kim['documents'] as List) d['status']],
        ['noFile', 'missing']);
    final rows = await call(
        'sam', 'get_logistics', {'groupId': 'g1', 'view': 'documents'});
    final first = (rows['travelers'] as List).first as Map;
    expect((first['visas'] as Map)['missing'], hasLength(2));
    for (final user in ['kim', 'jo', 'pat', 'zoe']) {
      await refused(
          user, 'get_logistics', {'groupId': 'g1', 'view': 'countries'});
    }
  });

  test('wrong fields say which, never what was in them', () async {
    for (final wrong in [
      {...details, 'birthDate': '1988-04-32'},
      {...details, 'number': 'X1234567' * 10},
      {...details, 'number': 1988},
      {...details, 'nationality': 'Joana'},
      {...details, 'countries': 'Joana'},
      {...details, 'personName': ['Joana']},
    ]) {
      await refused('jo', 'save_travel_document', wrong);
    }
  });

  test('every tool is described and marked', () {
    final tools = {for (final t in TrippyMcpToolDefinitions.tools) t.name: t};
    for (final name in TrippyMcpToolDefinitions.forDocuments) {
      final map = tools[name]!.toMap();
      expect((map['annotations'] as Map)['readOnlyHint'],
          name == 'trippy_list_travel_documents');
    }
  });
}
