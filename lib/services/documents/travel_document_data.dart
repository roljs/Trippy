import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/models.dart';

/// What the app reads about travel documents by itself, also offline, and the
/// rules of countries, which it also writes.
abstract class TravelDocumentData {
  Stream<List<TravelDocument>> watchPassports(String userId);

  /// Those of a trip, or only those of [travelerId], which is all that a
  /// Viewer may ask for
  Stream<List<TravelDocument>> watchTrip(String tripId, {String? travelerId});

  /// The rules by country of a trip or a group
  Stream<Map<String, EntryRule>> watchRules(
      {String? tripId, String? groupId});
  Future<void> saveRule(EntryRule rule, {String? tripId, String? groupId});

  /// The documents of [tripId] as the server has them now. Null if the user may
  /// not see them any more. Throws without a connection.
  Future<List<TravelDocument>?> current(String tripId, {String? travelerId});
}

class FirestoreTravelDocumentData implements TravelDocumentData {
  final FirebaseFirestore _db;
  FirestoreTravelDocumentData(this._db);

  static List<TravelDocument> _read(QuerySnapshot<Map<String, dynamic>> s) =>
      [for (final d in s.docs) TravelDocument.fromMap(d.data())];

  Query<Map<String, dynamic>> _ofTrip(String tripId, String? travelerId) {
    final all = _db.collection('trips/$tripId/travel_documents');
    return travelerId == null
        ? all
        : all.where('travelerId', isEqualTo: travelerId);
  }

  @override
  Stream<List<TravelDocument>> watchPassports(String userId) =>
      _db.collection('users/$userId/passports').snapshots().map(_read);

  @override
  Stream<List<TravelDocument>> watchTrip(String tripId, {String? travelerId}) =>
      _ofTrip(tripId, travelerId).snapshots().map(_read);

  CollectionReference<Map<String, dynamic>> _rules(
          String? tripId, String? groupId) =>
      _db.collection(tripId != null
          ? 'trips/$tripId/entry_rules'
          : 'trip_groups/$groupId/entry_rules');

  @override
  Stream<Map<String, EntryRule>> watchRules(
          {String? tripId, String? groupId}) =>
      _rules(tripId, groupId).snapshots().map((s) => {
            for (final d in s.docs) d.id: EntryRule.fromMap(d.id, d.data()),
          });

  @override
  Future<void> saveRule(EntryRule rule, {String? tripId, String? groupId}) {
    final doc = _rules(tripId, groupId).doc(rule.country);
    return rule.isEmpty ? doc.delete() : doc.set(rule.toMap());
  }

  @override
  Future<List<TravelDocument>?> current(String tripId,
      {String? travelerId}) async {
    try {
      return _read(await _ofTrip(tripId, travelerId)
          .get(const GetOptions(source: Source.server)));
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  }
}
