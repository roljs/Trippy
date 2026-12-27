import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/countries.dart';
import '../../models/models.dart';
import '../../state/travel_documents.dart';
import '../../state/travel_wallet_providers.dart';
import '../common/user_account_button.dart';
import '../ui/ui.dart';
import 'document_parts.dart';
import 'passport_sheet.dart';

/// The passports of the account: the user's own, and those of people they look
/// after, such as a child
class PassportsScreen extends ConsumerWidget {
  const PassportsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const PassportsScreen()));

  Future<void> _addPerson(BuildContext context, Iterable<String> known) async {
    final name =
        await showEditor<String>(context, (_) => _PersonSheet(known.toSet()));
    if (name == null || !context.mounted) return;
    await PassportSheet.showAdd(context, InAccount(personName: name));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final found = ref.watch(passportsProvider);
    final hasAccount = ref.watch(hasAccountProvider);
    final today = ref.watch(currentTimeProvider);
    final byPerson = <String, List<TravelDocument>>{'': []};
    for (final p in found.value ?? const <TravelDocument>[]) {
      (byPerson[p.personName] ??= []).add(p);
    }
    return PageFrame(
      title: 'Passports',
      subtitle: 'Kept in your account, for all your trips',
      body: !hasAccount
          ? EmptyState(
              icon: Icons.badge_outlined,
              title: 'Sign in to keep passports',
              text: 'They are kept in your account, where only you can see '
                  'them. A guest has none.',
              actions: [
                FilledButton(
                  key: const ValueKey('passports_sign_in'),
                  onPressed: () => chooseSignIn(context, ref),
                  child: const Text('Sign in'),
                ),
              ],
            )
          : found.hasError && !found.hasValue
              ? EmptyState.failed(
                  what: 'Your passports',
                  onRetry: () => ref.invalidate(passportsProvider))
              : !found.hasValue
                  ? const LoadingCards()
                  : PageList(children: [
                      for (final MapEntry(key: person, value: passports)
                          in byPerson.entries) ...[
                        GroupTitle(person.isEmpty ? 'You' : person),
                        if (passports.isNotEmpty)
                          RowBlock(children: [
                            for (final p in passports)
                              RowEntry(
                                key: ValueKey('passport_${p.id}'),
                                icon: Icons.badge_outlined,
                                title: p.name,
                                titleTag: endsBadge(p, today),
                                subtitle: [
                                  endsText(p),
                                  if (!p.hasFile && p.validUntil != null)
                                    'No picture yet',
                                ].join(' · '),
                                onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) => PassportScreen(p))),
                              ),
                          ]),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            key: ValueKey('add_passport_$person'),
                            onPressed: () => PassportSheet.showAdd(
                                context, InAccount(personName: person)),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Add passport'),
                          ),
                        ),
                      ],
                      OutlinedButton.icon(
                        key: const ValueKey('add_passport_person'),
                        onPressed: () => _addPerson(context, byPerson.keys),
                        icon: const Icon(Icons.person_add_alt_rounded),
                        label: const Text('Add a person'),
                      ),
                      const NoteBanner(
                        icon: Icons.lock_outline_rounded,
                        title: 'Only you can see these',
                        text: 'Others see a passport only in a trip where you '
                            'choose to use it.',
                      ),
                    ]),
    );
  }
}

/// Asks for the name of somebody the user looks after
class _PersonSheet extends StatefulWidget {
  final Set<String> known;
  const _PersonSheet(this.known);

  @override
  State<_PersonSheet> createState() => _PersonSheetState();
}

class _PersonSheetState extends State<_PersonSheet> {
  final _name = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _next() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name');
      return;
    }
    // One group for each person, however the name was typed this time
    Navigator.pop(context,
        widget.known.where((k) => sameTitle(k, name)).firstOrNull ?? name);
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
        title: 'Add a person',
        footer: FilledButton(
            key: const ValueKey('person_next'),
            onPressed: _next,
            child: const Text('Next')),
        children: [
          const Text('Somebody whose passport you look after, such as your '
              'child.'),
          TextField(
            key: const ValueKey('person_name'),
            controller: _name,
            autofocus: true,
            maxLength: 100,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _next(),
            decoration: InputDecoration(labelText: 'Name', errorText: _error),
          ),
        ],
      );
}

/// One passport of the account, and the trips it is used in
class PassportScreen extends ConsumerWidget {
  final TravelDocument passport;
  const PassportScreen(this.passport, {super.key});

  Future<void> _change(BuildContext context, WidgetRef ref, TravelDocument p,
      {bool isReplacing = false}) async {
    await PassportSheet.showChange(context, p, isReplacing: isReplacing);
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, TravelDocument p,
      List<PassportUse>? uses) async {
    final inTrips = await showDialog<bool>(
        context: context, builder: (_) => _RemoveDialog(uses));
    if (inTrips == null || !context.mounted) return;
    final navigator = Navigator.of(context);
    final server = ref.read(travelDocumentServerProvider);
    if (await attemptWithDocuments(
          context,
          () => server.delete(p.id, inTrips: inTrips),
          failed: 'The passport could not be removed',
          done: 'Passport removed',
        ) &&
        navigator.mounted) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref
            .watch(passportsProvider)
            .value
            ?.where((one) => one.id == passport.id)
            .firstOrNull ??
        passport;
    final uses = ref.watch(passportUsesProvider(p.id));
    final c = context.tide;
    return PageFrame(
      title: p.name,
      subtitle: p.personName.isEmpty ? 'Yours' : p.personName,
      actions: [
        IconButton(
          key: const ValueKey('passport_change'),
          tooltip: 'Change details',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _change(context, ref, p),
        ),
      ],
      body: PageList(children: [
        PassportFacts(p),
        const GroupTitle('Used in'),
        switch (uses) {
          AsyncValue(value: final uses?) when uses.isNotEmpty =>
            RowBlock(children: [
              for (final use in uses)
                RowEntry(
                  key: ValueKey('passport_use_${use.tripId}'),
                  icon: Icons.luggage_outlined,
                  title: use.title,
                  subtitle: use.isForWholeTrip
                      ? 'Every country'
                      : use.countries.map(Country.nameOf).join(', '),
                ),
            ]),
          AsyncValue(hasValue: true) => Text('No coming trip uses it yet.',
              style: TideText.body.copyWith(color: c.inkMuted)),
          AsyncValue(hasError: true) => Row(children: [
              Expanded(
                child: Text('Its trips could not be loaded.',
                    style: TideText.body.copyWith(color: c.inkMuted)),
              ),
              TextButton(
                  onPressed: () => ref.invalidate(passportUsesProvider(p.id)),
                  child: const Text('Try again')),
            ]),
          _ => const LinearProgressIndicator(),
        },
        OutlinedButton.icon(
          key: const ValueKey('passport_replace'),
          onPressed: () => _change(context, ref, p, isReplacing: true),
          icon: const Icon(Icons.autorenew_rounded),
          label: const Text('Replace with a new passport'),
        ),
        TextButton.icon(
          key: const ValueKey('passport_remove'),
          style: dangerTextButton(context),
          onPressed: () => _remove(context, ref, p, uses.value),
          icon: const Icon(Icons.delete_outline_rounded),
          label: const Text('Remove passport'),
        ),
      ]),
    );
  }
}

/// Closes with whether to take it out of coming trips too, or null.
class _RemoveDialog extends StatefulWidget {
  /// Null if they are not known
  final List<PassportUse>? uses;
  const _RemoveDialog(this.uses);

  @override
  State<_RemoveDialog> createState() => _RemoveDialogState();
}

class _RemoveDialogState extends State<_RemoveDialog> {
  bool _inTrips = true;

  @override
  Widget build(BuildContext context) {
    final uses = widget.uses;
    final one = uses?.length == 1;
    return AlertDialog(
      title: const Text('Remove this passport?'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(uses == null
            ? 'Trips that aren\'t over may use it.'
            : uses.isEmpty
                ? 'It is removed from your account with its picture. No '
                    'coming trip uses it.'
                : 'It is used in ${one ? '1 trip that isn\'t' : '${uses.length} trips that aren\'t'} '
                    'over: ${uses.map((use) => use.title).join(', ')}.'),
        if (uses == null || uses.isNotEmpty)
          SwitchEntry(
            switchKey: const ValueKey('remove_in_trips'),
            padding: const EdgeInsets.only(top: TideSpace.s3),
            title: one
                ? 'Take it out of that trip too'
                : 'Take it out of those trips too',
            value: _inTrips,
            onChanged: (on) => setState(() => _inTrips = on),
          ),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        TextButton(
          key: const ValueKey('remove_passport_confirm'),
          style: dangerTextButton(context),
          onPressed: () => Navigator.pop(context, _inTrips),
          child: const Text('Remove'),
        ),
      ],
    );
  }
}
