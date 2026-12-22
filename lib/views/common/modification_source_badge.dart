import 'package:flutter/material.dart';
import '../../core/theme/tide.dart';
import 'package:intl/intl.dart';

/// Clear UI badge displaying whether an entity was last modified via
/// MCP Server, showing a small robot icon with tooltip. Objects modified via UI
/// do not show a badge.
class ModificationSourceBadge extends StatelessWidget {
  final DateTime? lastModifiedAt;
  final String? lastModifiedSource;
  final bool isCompact;
  final bool showTime;

  const ModificationSourceBadge({
    super.key,
    required this.lastModifiedAt,
    this.lastModifiedSource,
    this.isCompact = false,
    this.showTime = true,
  });

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final isToday = now.year == dt.year && now.month == dt.month && now.day == dt.day;
    final isYesterday = now.year == dt.year &&
        now.month == dt.month &&
        now.day - dt.day == 1;

    final timeStr = DateFormat('h:mm a').format(dt);
    if (isToday) {
      return 'Today $timeStr';
    } else if (isYesterday) {
      return 'Yest $timeStr';
    } else {
      return '${DateFormat('MMM d').format(dt)}, $timeStr';
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isMcp = (lastModifiedSource?.toLowerCase() == 'mcp');
    if (!isMcp) {
      return const SizedBox.shrink();
    }

    final timeStr = lastModifiedAt != null ? _formatTime(lastModifiedAt!) : '';
    final tooltipText = lastModifiedAt != null
        ? 'Changed by your AI assistant at $timeStr'
        : 'Changed by your AI assistant';

    return Tooltip(
      message: tooltipText,
      child: Container(
        key: const ValueKey('modification_badge_mcp'),
        width: isCompact ? 18 : 24,
        height: isCompact ? 18 : 24,
        decoration: BoxDecoration(
          color: context.tide.primaryTint,
          borderRadius: BorderRadius.circular(TideRadius.small),
        ),
        child: Icon(Icons.smart_toy_rounded,
            size: isCompact ? 12 : 14, color: context.tide.onPrimaryTint),
      ),
    );
  }
}
