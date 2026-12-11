import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_file_entry.dart';
import 'adw_file_view_controller.dart';

/// Floating selection status pill displayed at the bottom of [AdwFileView].
class AdwFileSelectionStatusBar extends StatelessWidget {
  final AdwFileTabState tab;
  final List<AdwFileEntry> entries;

  const AdwFileSelectionStatusBar({
    super.key,
    required this.tab,
    required this.entries,
  });

  String _selectionSummary() {
    final selected = entries
        .where((e) => tab.selectedKeys.contains(e.path))
        .toList(growable: false);
    if (selected.isEmpty) return '';
    if (selected.length == 1) {
      final item = selected.first;
      return item.isDirectory
          ? '"${item.name}" selected'
          : '"${item.name}" selected (${formatAdwFileSize(item.sizeBytes)})';
    }
    final dirs = selected.where((e) => e.isDirectory).length;
    final files = selected.length - dirs;
    final totalBytes = selected
        .where((e) => !e.isDirectory)
        .fold<int>(0, (sum, e) => sum + e.sizeBytes);
    if (dirs > 0 && files == 0) {
      return '$dirs folders selected';
    }
    if (files > 0 && dirs == 0) {
      return '$files items selected (total ${formatAdwFileSize(totalBytes)})';
    }
    return '${selected.length} items selected (${formatAdwFileSize(totalBytes)})';
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final summary = _selectionSummary();
    if (summary.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colors.headerBarBackground.withValues(alpha: 0.94),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(10),
        ),
        border: Border.all(color: theme.colors.borderColor),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: 0.16),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        summary,
        style: theme.typography.caption.copyWith(
          color: theme.colors.windowForeground,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
