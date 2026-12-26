import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../common/attachment_card.dart';
import '../common/document_viewer.dart';
import '../common/item_tabs.dart';
import '../common/offline_sync_dialog.dart';
import '../dashboard/trip_editor.dart';
import '../plans/plan_parts.dart';
import '../../state/guided_tour_providers.dart';
import '../ui/ui.dart';

/// Every travel document of the active trip, with what today needs on top.
class TravelWalletScreen extends ConsumerStatefulWidget {
  const TravelWalletScreen({super.key});

  static Future<void> open(BuildContext context, WidgetRef ref) {
    ref.invalidate(currentTimeProvider);
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TravelWalletScreen()),
    );
  }

  @override
  ConsumerState<TravelWalletScreen> createState() => _TravelWalletScreenState();
}

class _TravelWalletScreenState extends ConsumerState<TravelWalletScreen> {
  @override
  void initState() {
    super.initState();
    reachedInTour(ref, TourPlace.wallet);
  }

  /// Both unset means "All".
  WalletSection? _section;
  bool _sharedOnly = false;

  /// Shown beside the list on wide windows
  String? _open;

  static const _list = 420.0;

  bool get _isAll => _section == null && !_sharedOnly;

  void _filter({WalletSection? section, bool sharedOnly = false}) =>
      setState(() {
        _section = section;
        _sharedOnly = sharedOnly;
      });

  void _save(WalletDocument doc, AttachmentMeta meta) {
    // Not awaited: offline, Firestore only completes once it is back online,
    // while the change already shows.
    attempt(context, () => saveWalletDocumentMeta(ref, doc, meta),
        failed: 'The document could not be changed');
  }

  static ViewedDocument _viewed(WalletDocument doc) => ViewedDocument(
        doc.attachment,
        source: doc.sourceTitle,
        code: doc.code,
        address: doc.address,
      );

  void _show(WalletDocument doc, List<WalletDocument> among, bool beside) {
    if (beside) {
      setState(() => _open = doc.attachment);
    } else {
      openAttachmentCarousel(context, ref,
          documents: [for (final one in among) _viewed(one)],
          initialIndex: among.indexOf(doc));
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(activeTripProvider);
    final docs = ref.watch(activeTripWalletDocumentsProvider);
    final beside = MediaQuery.sizeOf(context).width >= 900;
    return PageFrame(
      key: const ValueKey('travel_wallet_screen'),
      title: 'Travel Wallet',
      subtitle: trip?.title,
      actions: [
        if (trip != null && docs.isNotEmpty)
          IconButton(
            key: const ValueKey('wallet_offline_button'),
            icon: const Icon(Icons.cloud_download_outlined),
            tooltip: 'Save for offline',
            onPressed: () async {
              await OfflineSyncDialog.show(context, trip: trip);
              if (mounted) ref.invalidate(attachmentCachedProvider);
            },
          ),
      ],
      body: docs.isEmpty
          ? EmptyState(
              icon: Icons.wallet_rounded,
              title: 'No documents yet',
              text: 'Files you add to a flight, stay or activity are '
                  'collected here.',
              actions: [
                if (trip != null && ref.watch(canEditActiveTripProvider))
                  FilledButton.icon(
                    key: const ValueKey('wallet_add_document'),
                    onPressed: () => openTripEditor(context,
                        trip: trip, tab: ItemTab.docs),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add a document'),
                  ),
              ],
            )
          : !beside
              ? PageList(children: _content(docs, false))
              : Row(children: [
                  SizedBox(
                    width: _list,
                    child: PageList(children: _content(docs, true)),
                  ),
                  VerticalDivider(width: 1, color: context.tide.line),
                  Expanded(child: _pane(docs)),
                ]),
    );
  }

  Widget _pane(List<WalletDocument> docs) {
    final spotlight = ref.watch(walletSpotlightProvider);
    // What is needed first comes first, as in the list
    final order = {...spotlight, ...docs}.toList();
    final at = order.indexWhere((doc) => doc.attachment == _open);
    return DocumentViewer(
      key: ValueKey(order.length),
      canOpenElsewhere: true,
      documents: [for (final doc in order) _viewed(doc)],
      index: at < 0 ? 0 : at,
      onChanged: (index) =>
          setState(() => _open = order[index].attachment),
    );
  }

  List<Widget> _content(List<WalletDocument> docs, bool beside) {
    final shown = [
      for (final doc in docs)
        if (_isAll ||
            (_sharedOnly ? doc.isFromGroup : doc.section == _section))
          doc,
    ];
    return [
      if (_isAll) ?_today(docs, beside),
      const GroupTitle('Everything'),
      _filters(docs),
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: TideSpace.s6),
          child: Text('No documents here.',
              textAlign: TextAlign.center,
              style:
                  TideText.body.copyWith(color: context.tide.inkMuted)),
        )
      else
        _cards(shown, beside),
    ];
  }

  Widget? _today(List<WalletDocument> docs, bool beside) {
    final now = ref.watch(currentTimeProvider);
    final spotlight = ref.watch(walletSpotlightProvider);
    if (spotlight.isEmpty) return null;
    // One card for each flight, stay or activity, with its documents
    final today = <String, List<WalletDocument>>{};
    for (final doc in spotlight) {
      if (doc.isRelevantNow && doc.item != null) {
        today.putIfAbsent(_idOf(doc.item!), () => []).add(doc);
      }
    }
    final pinned = [
      for (final doc in spotlight)
        if (!doc.isRelevantNow) doc,
    ];
    return Column(
      key: const ValueKey('wallet_spotlight'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: TideSpace.s3,
      children: [
        GroupTitle(today.isEmpty ? 'Pinned' : 'Today'),
        for (final group in today.values)
          _TodayCard(
            documents: group,
            now: now,
            onOpen: (doc) => _show(doc, spotlight, beside),
          ),
        if (pinned.isNotEmpty) _cards(pinned, beside),
      ],
    );
  }

  static String _idOf(Object item) => switch (item) {
        final Flight f => 'flight_${f.id}',
        final Stay s => 'stay_${s.id}',
        final Activity a => 'activity_${a.id}',
        _ => '',
      };

  Widget _filters(List<WalletDocument> docs) {
    Widget chip(String id, String label, bool selected, VoidCallback onTap) =>
        TideChip(label,
            key: ValueKey('wallet_filter_$id'),
            icon: selected ? Icons.check_rounded : null,
            outlined: true,
            selected: selected,
            onTap: onTap);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(spacing: TideSpace.s2, children: [
        chip('all', 'All', _isAll, _filter),
        for (final section in WalletSection.values)
          if (section == _section || docs.any((d) => d.section == section))
            chip(section.name, section.label, section == _section,
                () => _filter(section: section)),
        if (_sharedOnly || docs.any((d) => d.isFromGroup))
          chip('shared', 'Shared by the group', _sharedOnly,
              () => _filter(sharedOnly: true)),
      ]),
    );
  }

  Widget _cards(List<WalletDocument> docs, bool beside) =>
      AttachmentCardLayout(children: [
        for (final doc in docs)
          AttachmentCard(
            attachment: doc.attachment,
            category: doc.category,
            isPinned: doc.isPinned,
            isOpen: beside && doc.attachment == _open,
            subtitle: doc.sourceTitle,
            badge: doc.ownerName ?? (doc.isFromGroup ? 'Group' : null),
            onOpen: () => _show(doc, docs, beside),
            onTogglePin: doc.canEdit
                ? () =>
                    _save(doc, doc.meta.copyWith(isPinned: !doc.isPinned))
                : null,
            onCategoryChanged: doc.canEdit
                ? (category) =>
                    _save(doc, doc.meta.copyWith(category: category))
                : null,
          ),
      ]);
}

/// Something of today or the next hours, with its documents and code
class _TodayCard extends StatelessWidget {
  final List<WalletDocument> documents;
  final DateTime now;
  final ValueChanged<WalletDocument> onOpen;

  const _TodayCard(
      {required this.documents, required this.now, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final code = documents.first.code;
    final (kind, title, subtitle) = _describe(documents.first.item!);
    return PlanCard(
      kind: kind,
      title: title,
      subtitle: subtitle,
      chips: [
        for (final doc in documents)
          TideChip(doc.title,
              icon: Icons.attach_file_rounded, onTap: () => onOpen(doc)),
        if (code != null) TideChip.copy(context, code),
      ],
    );
  }

  (PlanKind, String, String) _describe(Object item) {
    switch (item) {
      case final Flight flight:
        final leaving = flight.departureTime.isAfter(now);
        final at = leaving ? flight.departureTime : flight.arrivalTime;
        final terminal = flight.terminal?.trim() ?? '';
        final gate = flight.gate?.trim() ?? '';
        return (
          PlanKind.flight,
          flightName(flight),
          [
            '${leaving ? 'Departs' : 'Arrives'} '
                '${at.day == now.day ? '' : '${DateFormatters.weekdayShort.format(at)} '}'
                '${DateFormatters.time12.format(at)}',
            if (leaving && terminal.isNotEmpty) 'Terminal $terminal',
            if (leaving && gate.isNotEmpty) 'Gate $gate',
          ].join(' · '),
        );
      case final Stay stay:
        final arriving = stay.checkInDate.year == now.year &&
            stay.checkInDate.month == now.month &&
            stay.checkInDate.day == now.day;
        final from = stay.checkInTime;
        return (
          PlanKind.stay,
          stay.name,
          !arriving
              ? 'Tonight'
              : from == null || from.isEmpty
                  ? 'Check in today'
                  : 'Tonight · check in from '
                      '${DateFormatters.formatTimeString(from)}',
        );
      case final Activity activity:
        return (
          PlanKind.of(activity.category),
          activity.title,
          activityTime(activity),
        );
    }
    return (PlanKind.other, documents.first.sourceTitle, '');
  }
}
