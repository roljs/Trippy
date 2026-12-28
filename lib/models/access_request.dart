/// A change to who may do what, which an assistant can only prepare
enum AccessAction {
  appointCoManager('appoint_co_manager'),
  allowCoordination('allow_coordination'),
  makeTravelerOwner('make_traveler_owner'),
  handOverGroup('hand_over_group'),
  deleteGroup('delete_group'),
  deleteTrip('delete_trip'),

  /// Prepared by its own tool, not by that for access
  usePassport('use_passport');

  final String id;
  const AccessAction(this.id);

  static AccessAction? of(Object? id) =>
      values.where((a) => a.id == id).firstOrNull;
}

/// Holds IDs only. The app looks up the names itself, so that no text of an
/// assistant is part of what the user confirms.
class AccessRequest {
  final AccessAction action;
  final String? groupId;
  final String? tripId;

  /// Who gets the trip or the group
  final String? userId;

  /// The passport, whom it is for on the trip, and codes of the countries it
  /// is used for. Without countries, it is for all of them.
  final String? documentId;
  final String? travelerId;
  final List<String>? countries;

  const AccessRequest(this.action,
      {this.groupId,
      this.tripId,
      this.userId,
      this.documentId,
      this.travelerId,
      this.countries});

  Map<String, Object?> toMap() => {
        'action': action.id,
        'groupId': ?groupId,
        'tripId': ?tripId,
        'userId': ?userId,
        'documentId': ?documentId,
        'travelerId': ?travelerId,
        'countries': ?countries,
      };

  static AccessRequest? fromMap(Map<String, dynamic> map) =>
      switch (AccessAction.of(map['action'])) {
        final action? => AccessRequest(
            action,
            groupId: map['groupId'] as String?,
            tripId: map['tripId'] as String?,
            userId: map['userId'] as String?,
            documentId: map['documentId'] as String?,
            travelerId: map['travelerId'] as String?,
            countries: map['countries'] is List
                ? [for (final c in map['countries'] as List) '$c']
                : null,
          ),
        null => null,
      };
}
