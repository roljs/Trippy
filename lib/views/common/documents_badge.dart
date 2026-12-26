import 'package:flutter/material.dart';

import '../ui/ui.dart';

/// A small clip on a plan that has files or links. Nothing without them.
class DocumentsBadge extends StatelessWidget {
  final int count;

  /// Only the clip, in this color, to go with text
  final Color? inText;

  const DocumentsBadge(this.count, {super.key, this.inText});

  static String text(int count) =>
      '$count ${count == 1 ? 'document or link' : 'documents and links'}';

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    if (inText != null) {
      return Icon(Icons.attach_file_rounded,
          size: MediaQuery.textScalerOf(context).scale(14),
          color: inText,
          semanticLabel: text(count));
    }
    return Tooltip(
      message: text(count),
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: context.tide.primaryTint,
          borderRadius: BorderRadius.circular(TideRadius.small),
        ),
        child: Icon(Icons.attach_file_rounded,
            size: 12, color: context.tide.onPrimaryTint),
      ),
    );
  }
}
