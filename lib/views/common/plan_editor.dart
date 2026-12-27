import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../core/utils/map_launcher_helper.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/plan_actions.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'docs_and_links_section.dart';
import 'location_selection_dialog.dart';

/// What the editors of activities, flights and stays have in common: notes,
/// documents and links, saving, and asking before changes are lost.
mixin PlanEditor<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  /// The item as it was opened. Null for a new one.
  Object? get original;
  GroupItemType get type;
  AttachmentCategory get documentCategory;

  /// Everything that is only stored by [save]
  List<Object?> get fields;

  String notes = '';
  List<String> links = const [];
  List<String> attachments = const [];
  Map<String, AttachmentMeta> attachmentMeta = const {};
  bool visibleToGroup = true;

  /// Whether the user tried to save, so that errors are shown
  bool checked = false;
  bool saving = false;
  String? _failure;
  String _before = '';

  /// Call at the end of initState.
  void startEditor() => _before = _signature;

  String get _signature => [
        ...fields,
        visibleToGroup,
        if (original == null) ...[notes, ...links, ...attachments],
      ].join('\u0000');

  bool get hasChanges => !saving && _signature != _before;

  /// Whose item it is. Null for a new one.
  PlanOwner? get owner => original == null ? null : ownerOf(original!);

  /// New items are only offered to those who can add them.
  bool get canEdit {
    final item = owner;
    if (item == null) return true;
    return ref.watch(canEditActiveTripProvider) &&
        item.isOf(ref.watch(activeTripProvider)?.id,
            coordinates: ref.watch(coordinatesActiveGroupProvider));
  }

  /// The item as it is stored now, if it can be changed
  Object? get _stored => original == null
      ? null
      : ref.read(editableItemProvider((type: type, id: owner!.id)));

  Object? _watchStored() => original == null
      ? null
      : ref.watch(editableItemProvider((type: type, id: owner!.id)));

  Future<void> Function(String notes)? get notesSaver => _watchStored() == null
      ? null
      : (text) => ref.read(planActionsProvider).saveNotes(_stored!, text);

  void changeNotes(String text) => setState(() => notes = text);

  Widget get docs => PlanReceiver.of(context) != null
      ? const Text('Add documents afterwards, in the plan itself.')
      : DocsAndLinksSection(
        links: links,
        attachments: attachments,
        attachmentMeta: attachmentMeta,
        defaultCategory: documentCategory,
        tripId: ref.watch(activeTripProvider)?.id,
        canUpload: canEdit,
        canEdit: canEdit,
        onSaveAttachment: _watchStored() == null
            ? null
            : (attachment, {replaces, meta}) => saveAttachment(
                  ref.read(tripRepositoryProvider),
                  _stored!,
                  attachment,
                  replaces: replaces,
                  meta: meta,
                ),
        onLinksChanged: (value) => setState(() => links = value),
        onAttachmentsChanged: (value) => setState(() => attachments = value),
        onAttachmentMetaChanged: (value) =>
            setState(() => attachmentMeta = value),
      );

  /// Runs [store] and closes the editor. The editor stays open with everything
  /// in it if that does not work. [item] goes to the [PlanReceiver] instead, if
  /// there is one.
  Future<void> save(
      String name, Object item, Future<void> Function() store) async {
    final receiver = PlanReceiver.of(context);
    if (receiver != null) {
      final navigator = Navigator.of(context);
      if (await receiver.onItem(item) && mounted) navigator.pop();
      return;
    }
    setState(() {
      saving = true;
      _failure = null;
    });
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    try {
      await store();
      if (!mounted) return;
      navigator.pop();
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$name saved')));
    } catch (e) {
      debugPrint('Could not save $name: $e');
      if (!mounted) return;
      setState(() {
        saving = false;
        _failure = '$name could not be saved. Check your connection and try '
            'again.';
      });
    }
  }

  Widget footer(VoidCallback onSave) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_failure != null) ...[
            NoteBanner(
                icon: Icons.warning_amber_rounded,
                title: _failure!,
                tone: NoteTone.bad),
            const SizedBox(height: TideSpace.s3),
          ],
          BusyButton(
            key: const ValueKey('save_item'),
            label: PlanReceiver.of(context) == null ? 'Save' : 'Continue',
            busyLabel: 'Saving',
            busy: saving,
            onPressed: onSave,
          ),
        ],
      );

  /// Deletes the item after asking, and closes the editor.
  Widget deleteButton(String label) => Align(
        child: TextButton.icon(
          key: const ValueKey('delete_item'),
          style: dangerTextButton(context),
          icon: const Icon(Icons.delete_outline_rounded),
          label: Text(label),
          onPressed: saving
              ? null
              : () async {
                  final navigator = Navigator.of(context);
                  if (await deletePlan(context, ref, original!) && mounted) {
                    navigator.pop();
                  }
                },
        ),
      );
}

/// Takes a new plan from an editor below it, instead of the open trip
class PlanReceiver extends InheritedWidget {
  /// True closes the editor.
  final Future<bool> Function(Object item) onItem;
  const PlanReceiver({super.key, required this.onItem, required super.child});

  static PlanReceiver? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PlanReceiver>();

  @override
  bool updateShouldNotify(PlanReceiver oldWidget) => false;
}

String formatTime(TimeOfDay time) =>
    DateFormatters.time12.format(DateTime(2000, 1, 1, time.hour, time.minute));

/// "HH:mm", as times are stored
String storedTime(TimeOfDay time) => '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

TimeOfDay? parseTime(String? text) {
  final parts = (text ?? '').split(':');
  final hour = int.tryParse(parts.first);
  if (hour == null) return null;
  return TimeOfDay(
      hour: hour % 24,
      minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0);
}

/// A time of day, chosen on a clock
class TimeField extends StatelessWidget {
  final String label;
  final TimeOfDay? value;

  /// Where the clock starts if there is no value
  final TimeOfDay? suggested;
  final ValueChanged<TimeOfDay> onChanged;
  final String? error;

  const TimeField(
      {super.key,
      required this.label,
      required this.value,
      this.suggested,
      required this.onChanged,
      this.error});

  @override
  Widget build(BuildContext context) => ChoiceField(
        label: label,
        value: value == null ? null : formatTime(value!),
        hint: 'Add time',
        icon: Icons.schedule_rounded,
        error: error,
        onTap: () async {
          final picked = await showTimePicker(
            context: context,
            initialTime:
                value ?? suggested ?? const TimeOfDay(hour: 12, minute: 0),
          );
          if (picked != null) onChanged(picked);
        },
      );
}

class DateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final VoidCallback onTap;
  final String? error;

  const DateField(
      {super.key,
      required this.label,
      required this.value,
      required this.onTap,
      this.error});

  @override
  Widget build(BuildContext context) => ChoiceField(
        label: label,
        value: value == null ? null : DateFormatters.dayHeader.format(value!),
        icon: Icons.calendar_today_outlined,
        error: error,
        onTap: onTap,
      );
}

/// Small text between two fields that belong together, such as how long it is
class FieldNote extends StatelessWidget {
  final String text;
  const FieldNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(text,
      textAlign: TextAlign.center,
      style: TideText.detail.copyWith(color: context.tide.inkMuted));
}

/// An address that can be typed, or chosen from the user's own plans
class LocationField extends ConsumerWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final DateTime? date;
  final String? activityId;

  /// Which button opens the plans to choose from
  final Key? pickerKey;
  final ValueChanged<LocationSelectionResult>? onPicked;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onRemove;
  final Key? removeKey;

  const LocationField(
      {super.key,
      required this.controller,
      required this.label,
      this.hint = 'Address or place',
      this.date,
      this.activityId,
      this.pickerKey,
      this.onPicked,
      this.onChanged,
      this.onRemove,
      this.removeKey});

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextField(
        controller: controller,
        onChanged: onChanged,
        minLines: 1,
        maxLines: 2,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) => controller.text.trim().isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      icon: const Icon(Icons.map_outlined, size: 20),
                      tooltip: 'Open in Maps',
                      onPressed: () =>
                          MapLauncherHelper.openAddress(controller.text),
                    ),
            ),
            IconButton(
              key: pickerKey,
              icon: const Icon(Icons.location_on_outlined, size: 20),
              tooltip: 'Choose from your plans',
              onPressed: () async {
                final result = await chooseLocation(context, ref,
                    date: date, activityId: activityId);
                if (result == null) return;
                controller.text = result.location;
                onPicked?.call(result);
                onChanged?.call(result.location);
              },
            ),
            if (onRemove != null)
              IconButton(
                key: removeKey,
                icon: const Icon(Icons.close_rounded, size: 20),
                tooltip: 'Remove $label',
                onPressed: onRemove,
              ),
          ]),
        ),
      );
}

/// Lets the user choose a place from the stays, activities and flights.
Future<LocationSelectionResult?> chooseLocation(
    BuildContext context, WidgetRef ref,
    {DateTime? date, String? activityId}) {
  final trip = ref.read(activeTripProvider);
  final day = date ?? trip?.startDate ?? DateTime.now();
  final stays = ref.read(activeTripStaysProvider).value ?? const <Stay>[];
  final activities =
      ref.read(activeTripActivitiesProvider).value ?? const <Activity>[];
  final flights = ref.read(activeTripFlightsProvider).value ?? const <Flight>[];
  return LocationSelectionDialog.show(
    context: context,
    stays: [
      for (final s in stays)
        if (s.type != StayType.overnightFlight) s,
    ],
    dayActivities: [
      for (final a in activities)
        if (DateUtils.isSameDay(a.date, day)) a,
    ],
    allActivities: activities,
    dayFlights: flightsOn(flights, day),
    allFlights: flights,
    tripDays: trip?.daysList,
    initialDate: day,
    currentActivityId: activityId,
  );
}

/// Flights that leave, land or are in the air on [day]
List<Flight> flightsOn(List<Flight> flights, DateTime day) {
  final date = DateUtils.dateOnly(day);
  return flights.where((f) {
    final leaves = DateUtils.dateOnly(f.departureTime);
    var lands = DateUtils.dateOnly(f.arrivalTime);
    if (!lands.isAfter(leaves)) {
      lands = f.spansAcrossDays
          ? leaves.add(const Duration(days: 1))
          : leaves;
    }
    return !date.isBefore(leaves) && !date.isAfter(lands);
  }).toList();
}

/// One fact of an item that cannot be changed here
class FactRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  /// Copied when tapped
  final String? copies;

  /// Opened in Maps when tapped
  final String? address;

  const FactRow(this.icon, this.title,
      {super.key, this.subtitle, this.copies, this.address});

  @override
  Widget build(BuildContext context) => RowEntry(
        icon: icon,
        title: title,
        subtitle: subtitle ?? (address != null ? 'Open in Maps' : null),
        end: copies != null
            ? const Icon(Icons.copy_rounded, size: 20)
            : address != null
                ? const Icon(Icons.map_outlined, size: 20)
                : const SizedBox.shrink(),
        onTap: copies != null
            ? () => copyText(context, copies!, message: '$copies copied')
            : address != null
                ? () => MapLauncherHelper.openAddress(address!)
                : null,
      );
}

/// Above an item that belongs to another party of the group
class SharedItemNote extends StatelessWidget {
  final PlanOwner owner;
  final GroupItemType type;

  const SharedItemNote({super.key, required this.owner, required this.type});

  @override
  Widget build(BuildContext context) => NoteBanner(
        icon: Icons.groups_outlined,
        title: 'Group ${type.displayName.toLowerCase()} by '
            '${owner.ownerPartyName ?? 'another party'}',
        text: 'Only they can change it.',
      );
}
