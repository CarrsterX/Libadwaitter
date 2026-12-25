import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_file_entry.dart';
import 'adw_file_view_config.dart';
import 'adw_file_view_controller.dart';
import 'adw_file_view_scope.dart';

/// Floating selection status pill displayed at the bottom of [AdwFileView].
///
/// {@category Universal Views}
class AdwFileSelectionStatusBar extends StatelessWidget {
  final AdwFileTabState tab;
  final List<AdwFileEntry> entries;

  const AdwFileSelectionStatusBar({
    super.key,
    required this.tab,
    required this.entries,
  });

  String _selectionSummary(AdwFileViewLabels labels) {
    final selected = entries
        .where((e) => tab.selectedKeys.contains(e.path))
        .toList(growable: false);
    if (selected.isEmpty) return '';
    if (selected.length == 1) {
      final item = selected.first;
      if (item.isDirectory) {
        return labels.statusSelectedFolderBuilder?.call(item.name) ??
            '"${item.name}" selected';
      }
      final sizeStr = formatAdwFileSize(item.sizeBytes);
      return labels.statusSelectedFileBuilder?.call(item.name, sizeStr) ??
          '"${item.name}" selected ($sizeStr)';
    }
    final dirs = selected.where((e) => e.isDirectory).length;
    final files = selected.length - dirs;
    final totalBytes = selected
        .where((e) => !e.isDirectory)
        .fold<int>(0, (sum, e) => sum + e.sizeBytes);
    final totalStr = formatAdwFileSize(totalBytes);
    if (dirs > 0 && files == 0) {
      return labels.statusSelectedFoldersBuilder?.call(dirs) ??
          '$dirs folders selected';
    }
    if (files > 0 && dirs == 0) {
      return labels.statusSelectedFilesBuilder?.call(files, totalStr) ??
          '$files items selected (total $totalStr)';
    }
    return labels.statusSelectedMixedBuilder?.call(selected.length, totalStr) ??
        '${selected.length} items selected ($totalStr)';
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final labels =
        (AdwFileViewScope.maybeOf(context)?.config ?? const AdwFileViewConfig())
            .labels;
    final summary = _selectionSummary(labels);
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
            color: theme.colors.statusPillShadowColor,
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
