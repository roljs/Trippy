import 'package:flutter/material.dart';

import '../../core/utils/date_formatters.dart';
import '../common/documents_badge.dart';
import '../ui/ui.dart';
import 'day_places.dart';

/// The days of the trip in the header
class DayStrip extends StatefulWidget {
  final List<DateTime> days;
  final DateTime selected;
  final ValueChanged<DateTime> onSelected;

  const DayStrip(
      {super.key,
      required this.days,
      required this.selected,
      required this.onSelected});

  @override
  State<DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<DayStrip> {
  static const _gap = 4.0;
  final _scroll = ScrollController();
  double _each = 0;

  @override
  void initState() {
    super.initState();
    _showSelected(jump: true);
  }

  @override
  void didUpdateWidget(DayStrip old) {
    super.didUpdateWidget(old);
    if (!isSameDay(old.selected, widget.selected) ||
        old.days.length != widget.days.length) {
      _showSelected();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showSelected({bool jump = false}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final index =
            widget.days.indexWhere((d) => isSameDay(d, widget.selected));
        final position = _scroll.position;
        final to = (index * (_each + _gap) -
                (position.viewportDimension - _each) / 2)
            .clamp(0.0, position.maxScrollExtent);
        final calm = calmMotion(context);
        if (jump || calm == Duration.zero) {
          _scroll.jumpTo(to);
        } else {
          _scroll.animateTo(to, duration: calm, curve: TideMotion.ease);
        }
      });

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return SizedBox(
      height: scaler.scale(54),
      child: LayoutBuilder(builder: (context, box) {
        final least = scaler.scale(TideSpace.touch);
        final fits = widget.days.length * (least + _gap) - _gap;
        _each = fits <= box.maxWidth
            ? (box.maxWidth + _gap) / widget.days.length - _gap
            : least;
        return ListView.builder(
          key: const ValueKey('day_strip'),
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          // A sideways swipe here goes through the days of the strip.
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: widget.days.length,
          itemExtent: _each + _gap,
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.only(right: _gap),
            child: _day(context, widget.days[index]),
          ),
        );
      }),
    );
  }

  Widget _day(BuildContext context, DateTime day) {
    final c = context.tide;
    final selected = isSameDay(day, widget.selected);
    return Semantics(
      button: true,
      selected: selected,
      label: DateFormatters.dayHeader.format(day),
      excludeSemantics: true,
      child: Material(
        key: ValueKey('day_strip_${day.year}-${day.month}-${day.day}'),
        color: selected ? c.headerSelected : Colors.transparent,
        borderRadius: BorderRadius.circular(TideRadius.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.onSelected(day),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(DateFormatters.weekdayShort.format(day),
                  maxLines: 1,
                  style: TideText.caption.copyWith(
                      color: selected ? c.onHeaderSelected : c.onHeaderMuted)),
              Text('${day.day}',
                  maxLines: 1,
                  style: TideText.subhead.copyWith(
                      color: selected ? c.onHeaderSelected : c.onHeader)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where the day starts and ends, on the header or on the page
class DayAnchors extends StatelessWidget {
  final String wakeUp;
  final String sleep;
  final int wakeUpDocuments;
  final int sleepDocuments;
  final VoidCallback? onWakeUp;
  final VoidCallback? onSleep;
  final bool onHeader;

  const DayAnchors(
      {super.key,
      required this.wakeUp,
      required this.sleep,
      this.wakeUpDocuments = 0,
      this.sleepDocuments = 0,
      this.onWakeUp,
      this.onSleep,
      this.onHeader = false});

  @override
  Widget build(BuildContext context) => Row(children: [
        _tile(context, 'wake_up', 'Wake up', wakeUp, wakeUpDocuments,
            onWakeUp),
        const SizedBox(width: 8),
        _tile(context, 'sleep', 'Sleep at', sleep, sleepDocuments, onSleep),
      ]);

  Widget _tile(BuildContext context, String key, String label, String place,
      int documents, VoidCallback? onTap) {
    final c = context.tide;
    return Expanded(
      child: Material(
        key: ValueKey('day_anchor_$key'),
        color: onHeader ? c.headerWell : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TideRadius.control),
          side: onHeader ? BorderSide.none : BorderSide(color: c.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    maxLines: 1,
                    style: TideText.caption.copyWith(
                        color: onHeader ? c.onHeaderMuted : c.inkMuted)),
                Row(children: [
                  Flexible(
                    child: Text(place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TideText.bodyStrong
                            .copyWith(color: onHeader ? c.onHeader : c.ink)),
                  ),
                  DocumentsBadge(documents,
                      inText: onHeader ? c.onHeader : c.ink),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
