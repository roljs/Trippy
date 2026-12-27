import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/attachment_picker/attachment_picker.dart';
import '../../core/utils/countries.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/travel_documents.dart';
import '../common/document_viewer.dart';
import '../ui/ui.dart';
import 'document_camera.dart';

/// Lets the user choose a picture or PDF
final documentPickerProvider =
    Provider<Future<PickedAttachmentFile?> Function()>(
        (ref) => pickAttachmentFilePlatform);

/// Does [action] and says why if it did not work. True if it did.
Future<bool> attemptWithDocuments(
    BuildContext context, Future<void> Function() action,
    {required String failed, String? done}) async {
  final messenger = ScaffoldMessenger.of(context);
  String problem;
  try {
    await action();
    if (done != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(done)));
    }
    return true;
  } on DocumentProblem catch (e) {
    problem = e.text;
  } catch (e) {
    // Never what is in the document
    debugPrint('$failed: ${e.runtimeType}');
    problem = '$failed. Check your connection and try again.';
  }
  // It may have closed meanwhile
  // ignore: use_build_context_synchronously
  showFailure(context, messenger, problem);
  return false;
}

String endsText(TravelDocument d) => switch (d.validUntil) {
      final until? => 'Ends ${DateFormatters.dateAndYear.format(until)}',
      null => d.hasFile ? '1 file' : 'No picture yet',
    };

/// Marks a passport that ends within six months of [today], or has ended.
Widget? endsBadge(TravelDocument d, DateTime today) {
  final until = d.validUntil;
  if (until == null) return null;
  if (until.isBefore(DateUtils.dateOnly(today))) {
    return const StatusBadge('Ended',
        icon: Icons.warning_amber_rounded, tone: BadgeTone.warn);
  }
  return until.isBefore(addMonths(DateUtils.dateOnly(today), 6))
      ? const StatusBadge('Ends soon',
          icon: Icons.warning_amber_rounded, tone: BadgeTone.warn)
      : null;
}

class _PrivateDocument extends ViewedDocument {
  final TravelDocument document;
  final TravelDocumentFiles files;
  _PrivateDocument(this.document, this.files, {super.source})
      : super('travel_document:${document.id}', title: document.name);

  @override
  bool get isPrivate => true;
  @override
  bool get isImage => document.fileType!.startsWith('image/');
  @override
  bool get isPdf => document.fileType == 'application/pdf';

  @override
  Future<Uint8List?> load() async {
    try {
      return await files.file(document);
    } catch (e) {
      debugPrint('A travel document could not be opened: ${e.runtimeType}');
      return null;
    }
  }

  /// Another app or the browser would keep a copy.
  @override
  Future<bool> openElsewhere() async => false;
}

/// Shows its picture or PDF, which is never kept by this.
Future<void> openTravelDocument(
        BuildContext context, WidgetRef ref, TravelDocument document,
        {String? source}) =>
    DocumentViewerScreen.open(context, [
      _PrivateDocument(document, ref.read(travelDocumentFilesProvider),
          source: source),
    ]);

/// The file of a document that is being added or changed
class DocumentFileField extends ConsumerWidget {
  final PickedAttachmentFile? picked;

  /// With the file it has now
  final TravelDocument? document;
  final ValueChanged<PickedAttachmentFile?> onChanged;
  final bool enabled;
  final bool ofPassport;

  const DocumentFileField(
      {super.key,
      required this.picked,
      this.document,
      required this.onChanged,
      this.enabled = true,
      this.ofPassport = false});

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    try {
      final file = await ref.read(documentPickerProvider)();
      if (file != null) onChanged(file);
    } catch (e) {
      debugPrint('No file was chosen: ${e.runtimeType}');
      if (context.mounted) showMessage(context, 'The file could not be read');
    }
  }

  static String sizeText(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = picked;
    final kept = document;
    final has = file != null || (kept?.hasFile ?? false);
    final camera = ref.watch(documentCameraProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: TideSpace.s2,
      children: [
        if (has)
          RowBlock(children: [
            RowEntry(
              key: const ValueKey('document_file'),
              icon: Icons.insert_drive_file_outlined,
              title: file?.name ?? 'Picture or PDF',
              subtitle: file == null ? 'Tap to open' : sizeText(file.bytes.length),
              onTap: file != null || kept == null
                  ? null
                  : () => openTravelDocument(context, ref, kept),
              end: file == null
                  ? null
                  : IconButton(
                      tooltip: 'Remove file',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: enabled ? () => onChanged(null) : null,
                    ),
            ),
          ]),
        OutlinedButton.icon(
          key: const ValueKey('document_pick'),
          onPressed: enabled ? () => _pick(context, ref) : null,
          icon: const Icon(Icons.attach_file_rounded),
          label: Text(has ? 'Choose another file' : 'Add picture or PDF'),
        ),
        if (camera != null)
          OutlinedButton.icon(
            key: const ValueKey('document_photo'),
            onPressed: enabled
                ? () async {
                    final file = await camera(context, ofPassport: ofPassport);
                    if (file != null) onChanged(file);
                  }
                : null,
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Take photo'),
          ),
      ],
    );
  }
}

/// A date that is far from today, such as a birth date
class DocumentDateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final String hint;
  final String? error;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? first, last;

  /// Can be left out, and taken away again
  final bool isOptional;

  const DocumentDateField(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged,
      this.hint = 'Add date',
      this.error,
      this.first,
      this.last,
      this.isOptional = false});

  Future<void> _pick(BuildContext context) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final from = first ?? DateTime(1900);
    final to = last ?? DateTime(today.year + 30);
    var at = value ?? today;
    if (at.isBefore(from)) at = from;
    if (at.isAfter(to)) at = to;
    final picked = await showDatePicker(
      context: context,
      initialDate: at,
      firstDate: from,
      lastDate: to,
      initialDatePickerMode:
          value == null ? DatePickerMode.year : DatePickerMode.day,
      helpText: label,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final field = ChoiceField(
      label: label,
      value: value == null ? null : DateFormatters.dateAndYear.format(value!),
      hint: hint,
      icon: Icons.calendar_today_outlined,
      error: error,
      onTap: () => _pick(context),
    );
    if (!isOptional || value == null) return field;
    return Row(children: [
      Expanded(child: field),
      IconButton(
        tooltip: 'Remove $label',
        icon: const Icon(Icons.close_rounded, size: 20),
        onPressed: () => onChanged(null),
      ),
    ]);
  }
}

/// Everything about one passport. The number and birth date are asked from the
/// server only when the user wants to see them.
class PassportFacts extends ConsumerStatefulWidget {
  final TravelDocument passport;
  final String? source;
  const PassportFacts(this.passport, {super.key, this.source});

  @override
  ConsumerState<PassportFacts> createState() => _PassportFactsState();
}

class _PassportFactsState extends ConsumerState<PassportFacts> {
  PassportSecrets? _secrets;
  bool _loading = false;

  @override
  void didUpdateWidget(PassportFacts old) {
    super.didUpdateWidget(old);
    if (old.passport.updatedAt != widget.passport.updatedAt) _secrets = null;
  }

  Future<void> _show() async {
    setState(() => _loading = true);
    PassportSecrets? found;
    await attemptWithDocuments(
      context,
      () async => found =
          await ref.read(travelDocumentFilesProvider).secrets(widget.passport),
      failed: 'The number could not be loaded',
    );
    if (mounted) {
      setState(() {
        _secrets = found;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.passport;
    final secrets = _secrets;
    final country = p.nationality;
    final issuer = p.issuingCountry;
    return RowBlock(children: [
      p.hasFile
          ? RowEntry(
              key: const ValueKey('passport_picture'),
              icon: Icons.photo_outlined,
              title: 'Picture',
              subtitle: 'Tap to open',
              onTap: () =>
                  openTravelDocument(context, ref, p, source: widget.source),
            )
          : const RowEntry(
              icon: Icons.photo_outlined, title: 'No picture yet'),
      RowEntry(
        icon: Icons.calendar_today_outlined,
        title: p.validUntil == null
            ? 'No end date yet'
            : 'Valid until ${DateFormatters.dateAndYear.format(p.validUntil!)}',
        subtitle: [
          if (p.fullName.isNotEmpty) p.fullName,
          if (country != null) Country.nameOf(country),
        ].join(', '),
        titleTag: endsBadge(p, DateTime.now()),
      ),
      if (p.issuedOn != null || issuer != null && issuer != country)
        RowEntry(
          icon: Icons.account_balance_outlined,
          title: issuer == null
              ? 'Issued'
              : 'Issued by ${Country.nameOf(issuer)}',
          subtitle: p.issuedOn == null
              ? null
              : DateFormatters.dateAndYear.format(p.issuedOn!),
        ),
      if (p.hasNumber || p.hasBirthDate)
        if (secrets == null)
          RowEntry(
            key: const ValueKey('passport_show_number'),
            icon: Icons.visibility_outlined,
            title: p.hasNumber
                ? p.hasBirthDate
                    ? 'Show number and birth date'
                    : 'Show number'
                : 'Show birth date',
            end: _loading
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : null,
            onTap: _loading ? null : _show,
          )
        else ...[
          if (secrets.number case final number?)
            RowEntry(
              key: const ValueKey('passport_number'),
              icon: Icons.badge_outlined,
              title: number,
              subtitle: 'Passport number',
              end: const Icon(Icons.copy_rounded, size: 20),
              onTap: () => copyText(context, number),
            ),
          if (secrets.birthDate case final born?)
            RowEntry(
              icon: Icons.cake_outlined,
              title: DateFormatters.dateAndYear.format(born),
              subtitle: 'Date of birth',
            ),
        ],
    ]);
  }
}
