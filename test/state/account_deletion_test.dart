import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/data/repositories/trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/account_deletion.dart';

void main() {
  const me = 'user_current';

  test('the next owner is an editor, else another member, else nobody', () {
    expect(
      nextTripOwner({'v': MemberRole.viewer, 'e': MemberRole.editor}),
      'e',
    );
    expect(nextTripOwner({'v': 'viewer', 'e': 'editor'}), 'e');
    expect(nextTripOwner({'v': MemberRole.viewer}), 'v');
    expect(nextTripOwner({}), isNull);
  });

  group('AccountDeletion', () {
    late MockTripRepository repo;
    late List<String> removedFiles;
    late List<String> ownDataOf;
    late List<String?> tripsWhenFilesWent;

    AccountDeletion deletion() => AccountDeletion(
      trips: repo,
      removeFiles: (urls) async {
        removedFiles.addAll(urls);
        tripsWhenFilesWent.add(
          (await repo.getTripById('trip_italy_2026'))?.id,
        );
      },
      removeOwnData: (userId) async => ownDataOf.add(userId),
    );

    setUp(() async {
      repo = MockTripRepository();
      removedFiles = [];
      ownDataOf = [];
      tripsWhenFilesWent = [];
      // Only the user is in Italy; Japan is shared.
      final italy = (await repo.getTripById('trip_italy_2026'))!;
      await repo.updateTrip(
        italy.copyWith(
          members: {me: MemberRole.owner},
          attachments: ['https://firebasestorage.googleapis.com/v0/b/x/o/a.pdf'],
        ),
      );
    });

    test('deletes trips only the user is in, with their documents', () async {
      await deletion().removeData(me);

      expect(await repo.getTripById('trip_italy_2026'), isNull);
      expect(
        removedFiles,
        contains('https://firebasestorage.googleapis.com/v0/b/x/o/a.pdf'),
      );
      // The documents go while the trip still exists
      expect(tripsWhenFilesWent, ['trip_italy_2026']);
      expect(ownDataOf, [me]);
    });

    test('hands a shared trip to an editor and leaves it', () async {
      await deletion().removeData(me);

      final japan = (await repo.getTripById('trip_japan_2026'))!;
      expect(japan.ownerId, 'user_alex');
      expect(japan.members, {
        'user_alex': MemberRole.owner,
        'user_sam': MemberRole.viewer,
      });
    });

    test('leaves trips others own', () async {
      final japan = (await repo.getTripById('trip_japan_2026'))!;
      await repo.updateTrip(
        japan.copyWith(
          ownerId: 'user_alex',
          members: {
            'user_alex': MemberRole.owner,
            me: MemberRole.viewer,
          },
        ),
      );

      await deletion().removeData(me);

      final after = (await repo.getTripById('trip_japan_2026'))!;
      expect(after.ownerId, 'user_alex');
      expect(after.members.keys, ['user_alex']);
    });
  });
}
