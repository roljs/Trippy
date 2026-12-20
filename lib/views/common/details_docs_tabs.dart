import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// The `Details | Docs & Links (N)` switch at the top of the edit sheets.
class DetailsDocsTabs extends StatelessWidget {
  final bool showDocs;
  final int docsCount;
  final ValueChanged<bool> onChanged;

  const DetailsDocsTabs({
    super.key,
    required this.showDocs,
    required this.docsCount,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Row(
        children: [
          _tab('sheet_tab_details', 'Details', !showDocs, false),
          _tab(
            'sheet_tab_docs',
            docsCount == 0 ? 'Docs & Links' : 'Docs & Links ($docsCount)',
            showDocs,
            true,
          ),
        ],
      );

  Widget _tab(String key, String label, bool selected, bool docs) => Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            key: ValueKey(key),
            onTap: () => onChanged(docs),
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: selected ? AppColors.primary : AppColors.border,
                    width: selected ? 2.5 : 1,
                  ),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      );
}
