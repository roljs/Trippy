import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import 'travel_wallet_providers.dart';
import 'trip_providers.dart';

/// A passport or visa that is an attachment of the trip or one of its plans
typedef MovableDocument = ({
  String targetType,
  String targetId,
  String attachment,
  String title,
  String source,
  AttachmentCategory category,
});

/// Those of the open trip that the user may move to Docs. Only files stored in
/// Trippy can be, as the server makes their old links stop working.
final movableDocumentsProvider =
    Provider.autoDispose<List<MovableDocument>>((ref) {
  final tripId = ref.watch(activeTripProvider)?.id;
  if (tripId == null || !ref.watch(canEditActiveTripProvider)) return const [];
  bool isOwn(String? groupId, String? ownerTripId) =>
      groupId == null || groupId.isEmpty || ownerTripId == tripId;
  final found = <MovableDocument>[];
  for (final d in ref.watch(activeTripWalletDocumentsProvider)) {
    if (d.category != AttachmentCategory.visa &&
        d.category != AttachmentCategory.idPassport) {
      continue;
    }
    if (!d.attachment.contains('firebasestorage')) continue;
    final (String, String)? target = switch (d.holder) {
      final Trip t when t.id == tripId => ('trip', t.id),
      final Flight f when isOwn(f.groupId, f.ownerTripId) => ('flight', f.id),
      final Stay s when isOwn(s.groupId, s.ownerTripId) => ('stay', s.id),
      final Activity a when isOwn(a.groupId, a.ownerTripId) =>
        ('activity', a.id),
      _ => null,
    };
    if (target == null) continue;
    found.add((
      targetType: target.$1,
      targetId: target.$2,
      attachment: d.attachment,
      title: d.title,
      source: d.sourceTitle,
      category: d.category,
    ));
  }
  return found;
});
