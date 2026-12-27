import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/documents/document_cipher.dart';
import 'package:trippy/services/documents/document_vault_io.dart';
import 'package:trippy/state/travel_documents.dart';

import '../helpers/memory_firestore.dart';
import '../helpers/travel_documents.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late EncryptedVault vault;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    folder = Directory.systemTemp.createTempSync('trippy_vault');
    vault = EncryptedVault(folder: () async => Directory('${folder.path}/docs'));
  });
  tearDown(() => folder.deleteSync(recursive: true));

  final secret = Uint8List.fromList(utf8.encode('a picture of Joana Silva'));
  TravelDocument passport(String id, {String trip = 't1', int changed = 1}) =>
      TravelDocument(
        id: id,
        tripId: trip,
        kind: TravelDocumentKind.passport,
        hasNumber: true,
        updatedAt: DateTime(2027, 1, changed),
      );
  final content = (
    secrets: (number: 'X12345678', birthDate: DateTime(1988, 4, 12)),
    file: secret,
  );
  List<File> files() => Directory('${folder.path}/docs')
      .listSync()
      .whereType<File>()
      .toList();

  test('copies open again, and nothing of them can be read in the files',
      () async {
    await vault.save(passport('p1'), content);
    final found = (await vault.read('t1', 'p1'))!;
    expect(found.secrets, content.secrets);
    expect(found.file, secret);
    final stored = latin1.decode(files().single.readAsBytesSync());
    for (final text in ['X12345678', '1988', 'Joana', 'picture']) {
      expect(stored, isNot(contains(text)));
    }
    expect(files().single.path, isNot(contains('X12345678')));
  });

  test('a copy stays if the phone could not try to open it', () async {
    await vault.save(passport('p1'), content);
    final broken = EncryptedVault(
        folder: () async => Directory('${folder.path}/docs'),
        cipher: _BrokenCipher());
    expect(await broken.read('t1', 'p1'), isNull);
    expect((await vault.read('t1', 'p1'))!.file, secret);
  });

  test('a changed document takes the place of its old copy', () async {
    await vault.save(passport('p1'), content);
    await vault.save(passport('p1', changed: 2), (
      secrets: (number: 'NEW', birthDate: null),
      file: null,
    ));
    expect(files(), hasLength(1));
    expect(await vault.saved(), {
      't1': {'p1': DateTime(2027, 1, 2)},
    });
    final found = (await vault.read('t1', 'p1'))!;
    expect(found.secrets, (number: 'NEW', birthDate: null));
    expect(found.file, isNull);
  });

  test('a file that was changed or swapped is not opened', () async {
    await vault.save(passport('p1'), content);
    await vault.save(passport('p2'), content);
    final [one, two] = files()..sort((a, b) => a.path.compareTo(b.path));
    two.writeAsBytesSync(one.readAsBytesSync());
    expect(await vault.read('t1', 'p2'), isNull);
    final bytes = one.readAsBytesSync()..[30] ^= 1;
    one.writeAsBytesSync(bytes);
    expect(await vault.read('t1', 'p1'), isNull);
  });

  test('removing a trip leaves the others, and clearing leaves nothing',
      () async {
    await vault.save(passport('p1'), content);
    await vault.save(passport('p2', trip: 't2'), content);
    await vault.remove('t1');
    expect((await vault.saved()).keys, ['t2']);
    final left = files().single.readAsBytesSync();
    final name = files().single.path;
    await vault.clear();
    expect(await vault.saved(), isEmpty);
    // The key is gone, so a file that somebody kept is of no use
    File(name)
      ..createSync(recursive: true)
      ..writeAsBytesSync(left);
    expect(await vault.read('t2', 'p2'), isNull);
  });

  group('copies on the phone', () {
    late MemoryFirestore db;
    late TestDocumentServer server;
    late MemoryVault kept;
    late TravelDocumentFiles files;
    late Trip trip;
    late TravelDocument visa;

    void putTrip({bool withJo = true}) {
      trip = Trip(
        id: 't1',
        title: 'Mekong',
        destination: 'Hanoi, Vietnam',
        startDate: DateTime(2027, 11, 6),
        endDate: DateTime(2027, 11, 20),
        ownerId: 'kim',
        inviteCode: 'X',
        members: {
          'kim': MemberRole.owner,
          if (withJo) 'jo': MemberRole.viewer,
        },
        createdAt: DateTime(2027),
        updatedAt: DateTime(2027),
      );
      db.put('trips/t1', trip.toMap());
    }

    setUp(() async {
      db = MemoryFirestore();
      putTrip();
      server = TestDocumentServer(db, 'jo', now: () => DateTime.utc(2027, 10));
      kept = MemoryVault();
      files = TravelDocumentFiles(server, kept, TestDocumentData(server));
      visa = await server.addToTrip('t1', TravelDocumentKind.visa, {},
          travelerId: 'jo', id: 'visa_0123456789abcdef');
      visa = await server.setFile(
          visa.id, Uint8List.fromList(utf8.encode('%PDF-1.4 visa %%EOF')), 'v.pdf');
    });

    test('open without a connection once saved', () async {
      server.isOffline = true;
      await expectLater(files.file(visa), throwsA(isA<DocumentsUnavailable>()));
      expect(await files.save(visa), isFalse);
      server.isOffline = false;
      expect(await files.save(visa), isTrue);
      expect(await files.isSaved(visa), isTrue);
      server.isOffline = true;
      expect(utf8.decode(await files.file(visa)), contains('visa'));
    });

    test('go once the document is gone or access ended', () async {
      await files.save(visa);
      await files.refresh({'t1': trip}, 'jo');
      expect(kept.kept, hasLength(1));

      server.isOffline = true;
      await files.refresh({'t1': trip}, 'jo');
      expect(kept.kept, hasLength(1), reason: 'nobody knows yet');

      server.isOffline = false;
      await server.as('kim').delete(visa.id);
      await files.refresh({'t1': trip}, 'jo');
      expect(kept.kept, isEmpty);
    });

    test('go when the user is not on the trip any more', () async {
      await files.save(visa);
      await files.refresh({}, 'jo');
      expect(kept.kept, isEmpty);

      await files.save(visa);
      putTrip(withJo: false);
      await expectLater(files.file(visa), throwsA(isA<DocumentGone>()));
      expect(kept.kept, isEmpty);
    });
  });
}

class _BrokenCipher extends DartCipher {
  @override
  Future<Uint8List?> open(Uint8List sealed, Uint8List key, Uint8List about) =>
      throw PlatformException(code: 'arguments');
}
