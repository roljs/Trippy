import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../common/documents_badge.dart';
import '../../core/utils/attachment_upload_helper.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/utils/plan_text.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/plan_actions.dart';
import '../../state/trip_providers.dart';
import '../common/notes_view.dart';
import '../common/open_editors.dart';
import '../common/participant_lens_bar.dart';
import '../coordination/add_to_trips_sheet.dart';
import '../ui/ui.dart';

export '../../core/utils/plan_text.dart';

/// Does [action] and says so if it did not work. True if it did.
Future<bool> attempt(BuildContext context, Future<void> Function() action,
    {required String failed, String? done}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (done != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(done)));
    }
    return true;
  } catch (e) {
    debugPrint('$failed: $e');
    // It may have closed meanwhile
    showFailure(
        // ignore: use_build_context_synchronously
        context,
        messenger,
        '$failed. Check your connection and try again.');
    return false;
  }
}

/// Such as "6h 45m"
String durationText(Duration duration) =>
    '${duration.inHours}h ${duration.inMinutes.remainder(60)}m';

/// Opens Day at [date], and at [time] if given.
void showInDay(WidgetRef ref, DateTime date, [String? time]) {
  final parts = (time ?? '').split(':');
  final hour = int.tryParse(parts.first);
  if (hour != null) {
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    ref
        .read(dayPlannerScrollTargetMinuteProvider.notifier)
        .setMinute(hour * 60 + minute);
  }
  ref.read(navigationProvider.notifier).openDay(date);
}

/// Documents and links as chips that open them
List<Widget> documentChips(
        BuildContext context, List<String> attachments, List<String> links) =>
    [
      for (final document in attachments)
        TideChip(AttachmentUploadHelper.formatAttachmentLabel(document),
            icon: Icons.attach_file_rounded,
            onTap: () =>
                AttachmentUploadHelper.openAttachment(document, context)),
      for (final link in links)
        TideChip(AttachmentUploadHelper.formatLinkLabel(link),
            icon: Icons.link_rounded,
            onTap: () => AttachmentUploadHelper.openLink(link)),
    ];

/// The first lines of the notes on a card
Widget? notesOnCard(BuildContext context, String? notes) {
  if (notes == null || notes.trim().isEmpty) return null;
  return Text(notesPreview(notes),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TideText.body.copyWith(color: context.tide.inkMuted));
}

/// Whose item it is, for those of others and of the group
List<Widget> partyBadge<T>(ScopedItem<T> scoped, String key) => [
      if (scoped.isGroupItem || !scoped.isOwnParty)
        PartyAttributionBadge(
          key: ValueKey(key),
          label: scoped.partyName,
          color: scoped.color,
          isGroupItem: scoped.isGroupItem,
        ),
    ];

/// An activity that belongs to a flight or stay
class LinkedPlan extends ConsumerWidget {
  final Activity activity;

  /// The flight or stay. Null if it cannot be unlinked here.
  final Object? owner;
  final EdgeInsetsGeometry padding;

  const LinkedPlan(this.activity, {super.key, this.owner, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context, WidgetRef ref) => RowEntry(
        padding: padding,
        leading: KindIcon(PlanKind.of(activity.category),
            icon: _icon(activity.title), size: 32),
        title: activity.title,
        titleTag: DocumentsBadge(activity.documentCount),
        subtitle: [
          '${DateFormatters.shortDate.format(activity.date)}, '
              '${activityTime(activity)}',
          if (activity.transportDirection == 'to_airport')
            'to the airport'
          else if (activity.transportDirection == 'from_airport')
            'from the airport',
        ].join(', '),
        subtitleLines: 1,
        onTap: () => openActivityEditor(context, activity: activity),
        end: owner == null
            ? null
            : IconButton(
                key: ValueKey('unlink_activity_${activity.id}'),
                icon: const Icon(Icons.link_off_rounded, size: 20),
                tooltip: 'Unlink ${activity.title}',
                onPressed: () => attempt(
                  context,
                  () => ref.read(planActionsProvider).unlink(owner!, activity),
                  failed: 'It could not be unlinked',
                  done: 'Unlinked. ${activity.title} stays in your plans.',
                ),
              ),
      );

  static IconData? _icon(String title) {
    final text = title.toLowerCase().replaceFirst(' ', '-');
    if (text.startsWith('check-in')) return Icons.login_rounded;
    if (text.startsWith('check-out')) return Icons.logout_rounded;
    return null;
  }
}

/// Lets the user pick an activity for [owner], a flight or stay.
Future<void> linkPlanTo(
    BuildContext context, WidgetRef ref, Object owner) async {
  final flight = owner is Flight ? owner : null;
  final stay = owner is Stay ? owner : null;
  final linked = flight?.linkedActivityIds ?? stay!.linkedActivityIds;
  final kind =
      flight != null ? ActivityCategory.transport : ActivityCategory.stay;
  bool fits(Activity a) =>
      !linked.contains(a.id) &&
      (flight != null
          ? a.flightId != flight.id && a.category == kind
          : a.stayId != stay!.id);
  final options = [
    for (final a in ref.read(activeTripActivitiesProvider).value ??
        const <Activity>[])
      if (fits(a)) a,
  ]..sort((a, b) {
      final first = (a.category == kind ? 0 : 1) - (b.category == kind ? 0 : 1);
      return first != 0 ? first : a.startDateTime.compareTo(b.startDateTime);
    });
  final chosen = await showEditor<Activity>(
    context,
    (context) => SheetFrame(
      title: flight != null ? 'Link a transfer' : 'Link an activity',
      children: [
        if (options.isEmpty)
          EmptyState(
            icon: flight != null ? Icons.tram_outlined : Icons.event_outlined,
            title: flight != null ? 'No rides to link' : 'Nothing to link',
            text: flight != null
                ? 'Add the ride as an activity of the kind Transport first.'
                : 'Add an activity first.',
          )
        else
          RowBlock(children: [
            for (final a in options)
              RowEntry(
                key: ValueKey('link_${a.id}'),
                leading: KindIcon(PlanKind.of(a.category), size: 36),
                title: a.title,
                subtitle: '${DateFormatters.dayHeader.format(a.date)}, '
                    '${activityTime(a)}',
                onTap: () => Navigator.pop(context, a),
              ),
          ]),
      ],
    ),
  );
  if (chosen == null || !context.mounted) return;
  await attempt(
    context,
    () => ref.read(planActionsProvider).link(owner, chosen),
    failed: 'It could not be linked',
    done: '${chosen.title} is linked to '
        '${flight != null ? flightName(flight) : stay!.name}',
  );
}

/// Asks, then deletes a flight, stay or activity. True if it is gone.
Future<bool> deletePlan(
    BuildContext context, WidgetRef ref, Object item) async {
  final (name, shared) = switch (item) {
    final Flight f => (flightName(f), f.isGroupItem),
    final Stay s => (s.name, s.isGroupItem),
    final Activity a => (a.title, a.isGroupItem),
    _ => throw ArgumentError.value(item),
  };
  if (!await confirmDelete(context, name,
          text: 'Its notes and documents go with it. '
              '${shared ? 'It disappears for the whole group. ' : ''}'
              'This can\'t be undone.') ||
      !context.mounted) {
    return false;
  }
  return attempt(context, () => ref.read(planActionsProvider).delete(item),
      failed: '$name could not be deleted', done: '$name was deleted');
}

/// Asks, then shows the item to the whole group. True if it is shared.
Future<bool> sharePlan(BuildContext context, WidgetRef ref, Object item) async {
  final trip = ref.read(activeTripProvider);
  if (trip == null || !trip.isInGroup) return false;
  if (trip.isCoordinatedBy(ref.read(currentUserIdProvider))) {
    return AddToTripsSheet.show(context,
        groupId: trip.groupId!, item: item, sourceTripId: trip.id);
  }
  if (!await confirm(
        context,
        title: 'Share with the group?',
        text: 'It appears in the plans of every party, and changes there when '
            'you change it. Only your party can edit it.',
        action: 'Share',
      ) ||
      !context.mounted) {
    return false;
  }
  return attempt(
      context, () => ref.read(planActionsProvider).shareWithGroup(trip, item),
      failed: 'It could not be shared', done: 'Shared with the group');
}

/// The three dots of a flight, stay or activity
class PlanMenu extends ConsumerWidget {
  final Object item;
  final String name;

  /// Such as "flight"
  final String kind;
  final VoidCallback onEdit;
  final VoidCallback? onDocuments;
  final VoidCallback? onShowInDay;
  final List<MenuAction> more;
  final bool canShare;

  const PlanMenu(
      {super.key,
      required this.item,
      required this.name,
      required this.kind,
      required this.onEdit,
      this.onDocuments,
      this.onShowInDay,
      this.more = const [],
      this.canShare = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(activeTripProvider);
    final inGroup = trip?.isInGroup ?? false;
    final coordinates =
        trip?.isCoordinatedBy(ref.watch(currentUserIdProvider)) ?? false;
    return ActionsButton(
      tooltip: 'More for $name',
      title: name,
      actions: [
        MenuAction(Icons.edit_outlined, 'Edit', onEdit),
        if (onShowInDay != null)
          MenuAction(Icons.view_day_outlined, 'Show in Day', onShowInDay!),
        if (onDocuments != null)
          MenuAction(Icons.attach_file_rounded, 'Docs & Links', onDocuments!),
        ...more,
        if (canShare && inGroup)
          MenuAction(Icons.groups_outlined,
              coordinates ? 'Add to other trips' : 'Share as a group $kind',
              () => sharePlan(context, ref, item)),
        MenuAction(Icons.delete_outline_rounded, 'Delete',
            () => deletePlan(context, ref, item),
            destructive: true),
      ],
    );
  }
}
