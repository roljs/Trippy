import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';

/// The same table is tested against the security rules, in
/// test/rules/coordinator_rules.test.mjs.
void main() {
  final table = jsonDecode(File('test/fixtures/permissions.json')
      .readAsStringSync()) as Map<String, dynamic>;
  final roles = (table['roles'] as Map).cast<String, String>();
  final now = DateTime(2027);

  final group = TripGroup(
    id: 'g',
    title: 'Lisbon',
    destination: 'Lisbon',
    startDate: now,
    endDate: now,
    inviteCode: 'GRP-1',
    createdByUserId: 'alex',
    ownerUserId: 'alex',
    memberUserIds: const ['alex', 'bea', 'leo', 'vic'],
    partyTrips: const {},
    mode: GroupMode.coordinated,
    coordinators: {
      'alex': GroupCoordinator(name: 'Alex', joinedAt: now),
      'bea': GroupCoordinator(name: 'Bea', joinedAt: now),
    },
    createdAt: now,
    updatedAt: now,
  );
  Trip trip(String owner, Map<String, MemberRole> members,
          {required bool isCoordinated}) =>
      Trip(
        id: 't',
        title: 'Lisbon',
        destination: 'Lisbon',
        startDate: now,
        endDate: now,
        ownerId: owner,
        inviteCode: 'TRP-1',
        members: {owner: MemberRole.owner, ...members},
        travelers: const [Traveler(id: 't1', name: 'Leo')],
        travelerUserIds: const {'leo': 't1'},
        isCoordinated: isCoordinated,
        coordinatorIds: isCoordinated ? const ['alex', 'bea'] : const [],
        groupId: 'g',
        createdAt: now,
        updatedAt: now,
      );

  void check<A extends Enum>(String part, List<A> actions,
      bool Function(String user, A action) can,
      {bool isComplete = true}) {
    final rows = table[part] as Map<String, dynamic>;
    test(part, () {
      if (isComplete) {
        expect(rows.keys.toSet(), {for (final a in actions) a.name});
      }
      for (final MapEntry(:key, :value) in rows.entries) {
        final action = actions.byName(key);
        expect({
          for (final MapEntry(key: role, value: user) in roles.entries)
            if (can(user, action)) role,
        }, (value as List).toSet(), reason: '$part $key');
      }
    });
  }

  final coordinated = trip(
      'alex',
      const {
        'bea': MemberRole.editor,
        'leo': MemberRole.editor,
        'vic': MemberRole.viewer,
      },
      isCoordinated: true);
  final own = trip('leo', const {}, isCoordinated: false);
  check('group', GroupAction.values, group.can);
  check('trip', TripAction.values, coordinated.can);
  check('tripOfTraveler', TripAction.values, own.can, isComplete: false);
}
