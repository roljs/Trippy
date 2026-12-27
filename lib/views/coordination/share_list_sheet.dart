import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/sharing/share_text.dart';
import '../../state/group_logistics.dart';
import '../ui/ui.dart';

enum _List { arrivals, rooms, days }

/// Arrivals for a driver, rooms for a hotel, or the days for everybody
class ShareListSheet extends ConsumerStatefulWidget {
  final String groupId;
  final String title;
  const ShareListSheet({super.key, required this.groupId, required this.title});

  static Future<void> show(
          BuildContext context, String groupId, String title) =>
      showEditor(
          context, (_) => ShareListSheet(groupId: groupId, title: title));

  @override
  ConsumerState<ShareListSheet> createState() => _ShareListSheetState();
}

class _ShareListSheetState extends ConsumerState<ShareListSheet> {
  _List _list = _List.arrivals;

  @override
  Widget build(BuildContext context) {
    final parties = ref.watch(groupLogisticsProvider(widget.groupId));
    final notLoaded =
        parties.where((p) => p.isLoading || p.hasFailed).toList();
    final hidden = _list == _List.days ? privatePlans(parties) : 0;
    final text = switch (_list) {
      _List.arrivals => arrivalsText(widget.title, parties),
      _List.rooms => roomsText(widget.title, parties),
      _List.days => daysText(widget.title, parties),
    };
    final isEmpty = !text.contains('\n');
    return SheetFrame(
      title: 'Share a list',
      footer: Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const ValueKey('copy_list'),
            onPressed: isEmpty
                ? null
                : () => copyText(context, text, message: 'List copied'),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy'),
          ),
        ),
        const SizedBox(width: TideSpace.s3),
        Expanded(
          child: FilledButton.icon(
            key: const ValueKey('share_list'),
            onPressed: isEmpty
                ? null
                : () async {
                    if (await shareText(text, subject: widget.title)) return;
                    if (context.mounted) {
                      await copyText(context, text,
                          message: 'List copied. Paste it into a message.');
                    }
                  },
            icon: const Icon(Icons.ios_share_rounded),
            label: const Text('Share'),
          ),
        ),
      ]),
      children: [
        RowBlock(children: [
          for (final (list, icon, title, about) in const [
            (_List.arrivals, Icons.flight_land_rounded, 'Arrivals', 'For a driver'),
            (_List.rooms, Icons.bed_outlined, 'Rooms', 'For a hotel'),
            (_List.days, Icons.calendar_today_outlined, 'Day by day', 'For everybody'),
          ])
            RowEntry(
              key: ValueKey('list_${list.name}'),
              icon: icon,
              title: title,
              subtitle: about,
              selected: _list == list,
              onTap: () => setState(() => _list = list),
            ),
        ]),
        if (notLoaded.isNotEmpty)
          NoteBanner(
            icon: Icons.warning_amber_rounded,
            tone: NoteTone.warn,
            title: 'Not complete yet',
            text: 'Plans of ${namesOf(notLoaded)} are not loaded.',
          ),
        const GroupTitle('Preview'),
        SurfaceBlock(
          child: isEmpty
              ? Text('Nothing to list yet.',
                  style: TideText.body.copyWith(color: context.tide.inkMuted))
              : SelectableText(text,
                  key: const ValueKey('list_preview'), style: TideText.body),
        ),
        Text(
            hidden == 0
                ? 'Without notes, codes and documents.'
                : 'Without notes, codes, documents, and '
                    '${hidden == 1 ? '1 private plan' : '$hidden private plans'}.',
            style: TideText.detail.copyWith(color: context.tide.inkMuted)),
      ],
    );
  }
}
