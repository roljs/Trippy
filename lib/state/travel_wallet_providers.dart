import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/utils/attachment_upload_helper.dart';
import '../data/repositories/trip_repository.dart';
import '../models/models.dart';
import '../services/offline/attachment_cache_service.dart';
import '../services/offline/pdf_preview.dart';
import 'group_trip_providers.dart';
import 'plan_actions.dart';
import 'trip_providers.dart';

/// The time trip stages and the wallet are worked out from. Invalidate it to
/// catch up, for example when the app comes back to the foreground.
final currentTimeProvider = Provider<DateTime>((ref) => DateTime.now());

/// Stage of the active trip, from its own dates plus any Group Items it takes
/// part in. Looking at other parties does not change it.
final activeTripStageProvider = Provider<TripStage?>((ref) {
  final trip = ref.watch(activeTripProvider);
  if (trip == null) return null;
  final dates = [
    trip.startDate,
    trip.endDate,
    for (final a in ref.watch(activeGroupActivitiesProvider))
      if (a.appliesToParty(trip.id)) a.date,
    for (final s in ref.watch(activeGroupStaysProvider))
      if (s.appliesToParty(trip.id)) ...[s.checkInDate, s.checkOutDate],
    for (final f in ref.watch(activeGroupFlightsProvider))
      if (f.appliesToParty(trip.id)) ...[f.departureTime, f.arrivalTime],
  ]..sort();
  return TripStage.forDates(
    today: ref.watch(currentTimeProvider),
    start: dates.first,
    end: dates.last,
  );
});

/// The groups shown in the wallet, in order.
enum WalletSection {
  flights('Boarding passes'),
  ids('ID and visas'),
  stays('Stays'),
  tickets('Tickets'),
  tripDocs('Other');

  const WalletSection(this.label);
  final String label;
}

/// One attachment in the wallet, with the item it comes from.
class WalletDocument {
  /// The [Trip], [Flight], [Stay], [Activity] or [GroupPartyDetails] that
  /// holds the attachment.
  final Object holder;

  /// The [Flight], [Stay] or [Activity] it is for; null for trip documents.
  final Object? item;
  final String attachment;
  final String sourceTitle;
  final AttachmentCategory category;
  final AttachmentMeta meta;

  final bool isFromGroup;

  /// Set when another party shared it.
  final String? ownerName;
  final bool canEdit;

  /// When its flight, stay or activity starts; null for trip documents.
  final DateTime? when;
  final bool isRelevantNow;

  const WalletDocument({
    required this.holder,
    this.item,
    required this.attachment,
    required this.sourceTitle,
    required this.category,
    required this.meta,
    required this.canEdit,
    this.isFromGroup = false,
    this.ownerName,
    this.when,
    this.isRelevantNow = false,
  });

  String get title => AttachmentUploadHelper.formatAttachmentLabel(attachment);
  bool get isPinned => meta.isPinned;
  bool get isInSpotlight => isPinned || isRelevantNow;

  String? get code => _filled(switch (item) {
        final Flight f => f.bookingRef,
        final Stay s => s.confirmationCode,
        final Activity a => a.confirmationRef,
        _ => null,
      });

  /// Where it is used. Flights have none: the airport is in the booking.
  String? get address => _filled(switch (item) {
        final Stay s => s.address ?? s.name,
        final Activity a => a.location ?? a.fromLocation,
        _ => null,
      });

  static String? _filled(String? text) =>
      text == null || text.trim().isEmpty ? null : text.trim();

  WalletSection get section => switch (category) {
        AttachmentCategory.boardingPass => WalletSection.flights,
        AttachmentCategory.visa ||
        AttachmentCategory.idPassport =>
          WalletSection.ids,
        AttachmentCategory.hotelConfirmation => WalletSection.stays,
        AttachmentCategory.ticket => WalletSection.tickets,
        AttachmentCategory.insurance ||
        AttachmentCategory.other =>
          WalletSection.tripDocs,
      };
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

bool isFlightRelevantNow(Flight flight, DateTime now) {
  final nextDay = now.add(const Duration(hours: 24));
  return [flight.departureTime, flight.arrivalTime].any(
    (t) => _sameDay(t, now) || (t.isAfter(now) && !t.isAfter(nextDay)),
  );
}

/// Checking in today, or sleeping there tonight.
bool isStayRelevantNow(Stay stay, DateTime now) =>
    _sameDay(stay.checkInDate, now) ||
    stay.coversTransition(now, DateTime(now.year, now.month, now.day + 1));

bool isActivityRelevantNow(Activity activity, DateTime now) =>
    _sameDay(activity.date, now);

/// Every document of the active trip: its own items, Group Items it takes part
/// in, its own personal details on those, and details other parties shared.
final activeTripWalletDocumentsProvider =
    Provider.autoDispose<List<WalletDocument>>((ref) {
  final trip = ref.watch(activeTripProvider);
  if (trip == null) return const [];
  final canEdit = ref.watch(canEditActiveTripProvider);
  final now = ref.watch(currentTimeProvider);
  final docs = <WalletDocument>[];

  void add({
    required Object holder,
    Object? item,
    required List<String> attachments,
    required Map<String, AttachmentMeta> meta,
    required AttachmentCategory fallback,
    required String sourceTitle,
    DateTime? when,
    bool isRelevantNow = false,
    bool isFromGroup = false,
    String? ownerName,
  }) {
    for (final attachment in attachments) {
      final own = meta.of(attachment);
      docs.add(WalletDocument(
        holder: holder,
        item: item,
        attachment: attachment,
        sourceTitle: sourceTitle,
        category: own.category ?? fallback,
        // Another party's pin is theirs, not something this user chose.
        meta: ownerName == null ? own : own.copyWith(isPinned: false),
        canEdit: canEdit && ownerName == null,
        isFromGroup: isFromGroup,
        ownerName: ownerName,
        when: when,
        isRelevantNow: isRelevantNow,
      ));
    }
  }

  /// Adds an item's own attachments, then the personal details kept on it.
  void addItem({
    required Object item,
    required String id,
    required GroupItemType type,
    required List<String> attachments,
    required Map<String, AttachmentMeta> meta,
    required AttachmentCategory fallback,
    required String title,
    required DateTime when,
    required bool isRelevantNow,
    required String? groupId,
    required String? ownerTripId,
    required String? ownerPartyName,
  }) {
    void addFrom(
      Object holder,
      List<String> attachments,
      Map<String, AttachmentMeta> meta, {
      required bool isFromGroup,
      String? ownerName,
    }) =>
        add(
          holder: holder,
          item: item,
          attachments: attachments,
          meta: meta,
          fallback: fallback,
          sourceTitle: title,
          when: when,
          isRelevantNow: isRelevantNow,
          isFromGroup: isFromGroup,
          ownerName: ownerName,
        );

    final isGroupItem = groupId != null && groupId.isNotEmpty;
    addFrom(
      item,
      attachments,
      meta,
      isFromGroup: isGroupItem,
      ownerName: !isGroupItem || ownerTripId == trip.id
          ? null
          : ownerPartyName ?? 'Group',
    );
    if (!isGroupItem) return;
    final mine = ref.watch(myGroupPartyDetailsProvider((
      groupId: groupId,
      itemType: type,
      itemId: id,
      partyTripId: trip.id,
    ))).value;
    if (mine != null) {
      addFrom(mine, mine.attachments, mine.attachmentMeta, isFromGroup: false);
    }
    final shared = ref.watch(sharedGroupPartyDetailsProvider((
      groupId: groupId,
      itemType: type,
      itemId: id,
    ))).value;
    for (final details in shared ?? const <GroupPartyDetails>[]) {
      if (details.partyTripId == trip.id) continue;
      addFrom(
        details,
        details.attachments,
        details.attachmentMeta,
        isFromGroup: true,
        ownerName: details.partyDisplayName,
      );
    }
  }

  for (final f in [
    ...?ref.watch(activeTripFlightsProvider).value,
    ...ref
        .watch(activeGroupFlightsProvider)
        .where((f) => f.appliesToParty(trip.id)),
  ]) {
    addItem(
      item: f,
      id: f.id,
      type: GroupItemType.flight,
      attachments: f.attachments,
      meta: f.attachmentMeta,
      fallback: AttachmentCategory.boardingPass,
      title: '${f.airline} ${f.flightNumber}'.trim(),
      when: f.departureTime,
      isRelevantNow: isFlightRelevantNow(f, now),
      groupId: f.groupId,
      ownerTripId: f.ownerTripId,
      ownerPartyName: f.ownerPartyName,
    );
  }
  for (final s in [
    ...?ref.watch(activeTripStaysProvider).value,
    ...ref
        .watch(activeGroupStaysProvider)
        .where((s) => s.appliesToParty(trip.id)),
  ]) {
    addItem(
      item: s,
      id: s.id,
      type: GroupItemType.stay,
      attachments: s.attachments,
      meta: s.attachmentMeta,
      fallback: AttachmentCategory.hotelConfirmation,
      title: s.name,
      when: s.checkInDate,
      isRelevantNow: isStayRelevantNow(s, now),
      groupId: s.groupId,
      ownerTripId: s.ownerTripId,
      ownerPartyName: s.ownerPartyName,
    );
  }
  for (final a in [
    ...?ref.watch(activeTripActivitiesProvider).value,
    ...ref
        .watch(activeGroupActivitiesProvider)
        .where((a) => a.appliesToParty(trip.id)),
  ]) {
    addItem(
      item: a,
      id: a.id,
      type: GroupItemType.activity,
      attachments: a.attachments,
      meta: a.attachmentMeta,
      fallback: AttachmentCategory.ticket,
      title: a.title,
      when: a.startDateTime,
      isRelevantNow: isActivityRelevantNow(a, now),
      groupId: a.groupId,
      ownerTripId: a.ownerTripId,
      ownerPartyName: a.ownerPartyName,
    );
  }
  add(
    holder: trip,
    attachments: trip.attachments,
    meta: trip.attachmentMeta,
    fallback: AttachmentCategory.other,
    sourceTitle: trip.title,
  );

  int compare(WalletDocument a, WalletDocument b) {
    final bySection = a.section.index.compareTo(b.section.index);
    if (bySection != 0) return bySection;
    if (a.when == null || b.when == null) {
      return (a.when == null ? 1 : 0) - (b.when == null ? 1 : 0);
    }
    return a.when!.compareTo(b.when!);
  }

  return docs..sort(compare);
});

/// "Right Now / Today": what today needs first, then pinned essentials.
final walletSpotlightProvider = Provider.autoDispose<List<WalletDocument>>((ref) {
  final docs = ref.watch(activeTripWalletDocumentsProvider);
  return [
    ...docs.where((d) => d.isRelevantNow),
    ...docs.where((d) => d.isPinned && !d.isRelevantNow),
  ];
});

/// Whether an attachment can be opened offline, by URL.
final attachmentCachedProvider = FutureProvider.autoDispose
    .family<bool, String>((ref, url) => AttachmentCacheService().isCached(url));

/// The saved copy of an image attachment, or null when there is none.
final attachmentThumbnailProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>(
        (ref, url) => AttachmentCacheService().getCachedBytes(url));

/// Draws previews. Tests replace it, as they have no PDF library.
final pdfPreviewDrawerProvider =
    Provider<Future<Uint8List?> Function(Uint8List pdf)>((_) => drawPdfPreview);

/// The top of a PDF as a picture, or null when there is none. Gets the file
/// first if needed, which also saves it for offline use, like opening it.
final pdfPreviewProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>((ref, attachment) {
  final draw = ref.watch(pdfPreviewDrawerProvider);
  var isShown = true;
  ref.onDispose(() => isShown = false);
  // One after the other: a wallet can hold many large files
  final preview = _lastPreview.then((_) async {
    if (!isShown) return null;
    final cache = AttachmentCacheService();
    final wasSaved = await cache.isCached(attachment);
    final pdf = await cache.downloadAndCache(attachment) ??
        await cache.getCachedBytes(attachment);
    if (pdf == null || !isShown) return null;
    if (!wasSaved) ref.invalidate(attachmentCachedProvider(attachment));
    return draw(pdf);
  });
  _lastPreview = preview.then<void>((_) {}, onError: (_) {});
  return preview;
});
Future<void> _lastPreview = Future.value();

/// Saves a document's category or pin on the item it belongs to.
Future<void> saveWalletDocumentMeta(
  WidgetRef ref,
  WalletDocument document,
  AttachmentMeta meta,
) =>
    saveAttachment(
      ref.read(tripRepositoryProvider),
      document.holder,
      document.attachment,
      meta: meta.copyWith(
        mimeType: AttachmentCacheService.resolveMimeType(document.attachment),
      ),
    );

/// The flight, stay or activity as it is stored now, if this user may change
/// it. Null for an item that is not saved yet or belongs to another party.
final editableItemProvider = Provider.autoDispose
    .family<Object?, ({GroupItemType type, String id})>((ref, key) {
  final tripId = ref.watch(activeTripProvider)?.id;
  if (tripId == null || !ref.watch(canEditActiveTripProvider)) return null;
  final coordinates = ref.watch(coordinatesActiveGroupProvider);
  bool isOurs(Object item) {
    final owner = ownerOf(item);
    return !owner.isGroupItem || owner.isOf(tripId, coordinates: coordinates);
  }

  switch (key.type) {
    case GroupItemType.flight:
      for (final f in [
        ...?ref.watch(activeTripFlightsProvider).value,
        ...ref.watch(activeGroupFlightsProvider),
      ]) {
        if (f.id == key.id && isOurs(f)) {
          return f;
        }
      }
    case GroupItemType.stay:
      for (final s in [
        ...?ref.watch(activeTripStaysProvider).value,
        ...ref.watch(activeGroupStaysProvider),
      ]) {
        if (s.id == key.id && isOurs(s)) {
          return s;
        }
      }
    case GroupItemType.activity:
      for (final a in [
        ...?ref.watch(activeTripActivitiesProvider).value,
        ...ref.watch(activeGroupActivitiesProvider),
      ]) {
        if (a.id == key.id && isOurs(a)) {
          return a;
        }
      }
  }
  return null;
});

/// Saves one attachment on [holder], the stored [Trip], [Flight], [Stay],
/// [Activity] or [GroupPartyDetails], and leaves everything else on it alone.
/// It takes the place of [replaces], or is added when it is new.
Future<void> saveAttachment(
  TripRepository repo,
  Object holder,
  String attachment, {
  String? replaces,
  AttachmentMeta? meta,
}) async {
  List<String> list(List<String> existing) {
    final index = existing.indexOf(replaces ?? attachment);
    if (index >= 0) return [...existing]..[index] = attachment;
    return existing.contains(attachment) ? existing : [...existing, attachment];
  }

  Map<String, AttachmentMeta> update(Map<String, AttachmentMeta> existing) =>
      meta == null ? existing : existing.withMeta(attachment, meta);

  switch (holder) {
    case final Trip t:
      await repo.updateTrip(t.copyWith(
        attachments: list(t.attachments),
        attachmentMeta: update(t.attachmentMeta),
        lastModifiedSource: 'ui',
      ));
    case final Flight f:
      final updated = f.copyWith(
        attachments: list(f.attachments),
        attachmentMeta: update(f.attachmentMeta),
        lastModifiedSource: 'ui',
      );
      await (f.isGroupItem
          ? repo.updateGroupFlight(updated)
          : repo.updateFlight(updated));
    case final Stay s:
      final updated = s.copyWith(
        attachments: list(s.attachments),
        attachmentMeta: update(s.attachmentMeta),
        lastModifiedSource: 'ui',
      );
      await (s.isGroupItem
          ? repo.updateGroupStay(updated)
          : repo.updateStay(updated));
    case final Activity a:
      final updated = a.copyWith(
        attachments: list(a.attachments),
        attachmentMeta: update(a.attachmentMeta),
        lastModifiedSource: 'ui',
      );
      await (a.isGroupItem
          ? repo.updateGroupActivity(updated)
          : repo.updateActivity(updated));
    case final GroupPartyDetails d:
      await repo.saveGroupPartyDetails(d.copyWith(
        attachments: list(d.attachments),
        attachmentMeta: update(d.attachmentMeta),
      ));
  }
}
