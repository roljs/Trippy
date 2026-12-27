import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/countries.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_documents.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';
import 'add_document_sheet.dart';
import 'docs_view.dart';
import 'document_parts.dart';
import 'passport_sheet.dart';
import 'pick_passport_sheet.dart';

/// One passport or other document of the open trip
class TripDocumentScreen extends ConsumerWidget {
  final TravelDocument document;

  /// Where it was opened from
  final String? country;
  const TripDocumentScreen(this.document, {super.key, this.country});

  static Future<void> open(BuildContext context, TravelDocument document,
          {String? country}) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => TripDocumentScreen(document, country: country)));

  Future<void> _remove(BuildContext context, WidgetRef ref, TravelDocument d,
      bool isMine) async {
    if (!await confirm(
          context,
          title: isMine ? 'Take your passport back?' : 'Remove ${d.name}?',
          text: isMine
              ? 'This trip no longer has it, and nobody here can open it. It '
                  'stays in your account.'
              : 'It is removed from this trip with its file. This can\'t be '
                  'undone.',
          action: isMine ? 'Take it back' : 'Remove',
          destructive: true,
        ) ||
        !context.mounted) {
      return;
    }
    final navigator = Navigator.of(context);
    if (await attemptWithDocuments(context,
            () => ref.read(travelDocumentServerProvider).delete(d.id),
            failed: 'It could not be removed', done: '${d.name} removed') &&
        navigator.mounted) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(activeTripDocumentsProvider);
    final d =
        docs?.documents.where((one) => one.id == document.id).firstOrNull;
    if (docs == null || d == null) {
      return PageFrame(
        title: document.name,
        body: const EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'This document isn\'t here any more',
          text: 'It was removed, or you can\'t open it any more.',
        ),
      );
    }
    final me = ref.watch(currentUserIdProvider);
    final traveler =
        docs.travelers.where((t) => t.id == d.travelerId).firstOrNull;
    final fromMe = d.sourceUserId == me;
    final readers = docs.trip.namesOf(
        docs.trip.documentReaders(d.travelerId).difference({me}),
        ref.watch(activeGroupProvider).value);
    final where = d.isForWholeTrip
        ? 'Every country${d.isPassport ? ' without another passport' : ''}'
        : d.countries.isEmpty
            ? 'No country yet'
            : countryNames(d.countries);
    return PageFrame(
      title: d.name,
      subtitle: traveler?.name ?? docs.trip.title,
      actions: [
        // A copy is changed where it came from
        if (d.sourcePassportId == null)
          IconButton(
            key: const ValueKey('document_change'),
            tooltip: 'Change details',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => d.isPassport
                ? PassportSheet.showChange(context, d)
                : AddDocumentSheet.show(context, document: d),
          ),
      ],
      body: PageList(children: [
        if (d.isPassport)
          PassportFacts(d, source: traveler?.name)
        else
          RowBlock(children: [
            d.hasFile
                ? RowEntry(
                    key: const ValueKey('document_open'),
                    icon: Icons.insert_drive_file_outlined,
                    title: 'Picture or PDF',
                    subtitle: 'Tap to open',
                    onTap: () => openTravelDocument(context, ref, d,
                        source: traveler?.name),
                  )
                : const RowEntry(
                    icon: Icons.insert_drive_file_outlined,
                    title: 'No file yet',
                    subtitle: 'It counts once its picture or PDF is here',
                    subtitleLines: 2,
                  ),
            if (d.validUntil case final until?)
              RowEntry(
                icon: Icons.calendar_today_outlined,
                title:
                    'Valid until ${DateFormatters.dateAndYear.format(until)}',
              ),
          ]),
        RowBlock(children: [
          RowEntry(
            icon: Icons.public_rounded,
            title: d.isPassport ? 'Used in' : 'Counts for',
            subtitle: where,
            subtitleLines: 3,
          ),
          RowEntry(
            icon: Icons.visibility_outlined,
            title: 'Who can open it',
            subtitle: readers.isEmpty ? 'Only you' : 'You, ${readers.join(', ')}',
            subtitleLines: 3,
          ),
          if (d.sourcePassportId != null)
            RowEntry(
              icon: Icons.account_circle_outlined,
              title: fromMe ? 'From your account' : 'From an account',
              subtitle: fromMe
                  ? 'Change it in Passports, in your account menu'
                  : 'Only its owner can change it',
              subtitleLines: 2,
            ),
          if (d.isByAssistant)
            const RowEntry(
                icon: Icons.smart_toy_outlined,
                title: 'Added by an assistant',
                subtitle: 'Please check its details'),
        ]),
        if (d.isPassport && docs.visits.isNotEmpty)
          OutlinedButton.icon(
            key: const ValueKey('choose_other_passport'),
            onPressed: () => PickPassportSheet.show(context,
                travelerId: d.travelerId,
                country: country ??
                    d.countries.firstOrNull ??
                    docs.visits.first.code),
            icon: const Icon(Icons.swap_horiz_rounded),
            label: Text(country == null
                ? 'Use another passport'
                : 'Use another passport for ${Country.nameOf(country!)}'),
          ),
        TextButton.icon(
          key: const ValueKey('document_remove'),
          style: dangerTextButton(context),
          onPressed: () => _remove(context, ref, d, fromMe),
          icon: const Icon(Icons.delete_outline_rounded),
          label: Text(fromMe ? 'Take it back' : 'Remove from this trip'),
        ),
      ]),
    );
  }
}
