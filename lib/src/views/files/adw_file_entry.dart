import 'package:flutter/widgets.dart';

/// Immutable representation of a file or directory in [AdwFileView].
@immutable
class AdwFileEntry {
  final String path;
  final String name;
  final bool isDirectory;
  final int sizeBytes;
  final DateTime? modified;
  final bool isHidden;
  final bool isSymlink;

  const AdwFileEntry({
    required this.path,
    required this.name,
    required this.isDirectory,
    this.sizeBytes = 0,
    this.modified,
    this.isHidden = false,
    this.isSymlink = false,
  });
}

/// Semantic kind for a quick-access place in [AdwFileView].
enum AdwFilePlaceKind {
  home,
  desktop,
  documents,
  downloads,
  music,
  pictures,
  videos,
  drive,
  trash,
  folder,
}

/// Quick-access place entry shown in [AdwFileView].
@immutable
class AdwFilePlace {
  final String label;
  final String path;
  final AdwFilePlaceKind kind;
  final Widget? icon;
  final bool isBookmark;

  const AdwFilePlace({
    required this.label,
    required this.path,
    this.kind = AdwFilePlaceKind.folder,
    this.icon,
    this.isBookmark = false,
  });
}

/// Formats a byte count into a compact human-readable string.
String formatAdwFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  double value = bytes / 1024.0;
  int unitIndex = 0;
  while (value >= 1024.0 && unitIndex < units.length - 1) {
    value /= 1024.0;
    unitIndex++;
  }
  final formatted =
      value >= 10 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
  return '$formatted ${units[unitIndex]}';
}

/// Formats a modification timestamp into a concise date string.
String formatAdwModifiedDate(DateTime? dt) {
  if (dt == null) return '—';
  final local = dt.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}

/// Formats a modification timestamp as relative elapsed time (matching Nautilus).
String formatAdwRelativeModified(DateTime? dt) {
  if (dt == null) return '—';
  final diff = DateTime.now().difference(dt.toLocal());
  if (diff.isNegative || diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) {
    final m = diff.inMinutes;
    return m == 1 ? '1 minute ago' : '$m minutes ago';
  }
  if (diff.inHours < 24) {
    final h = diff.inHours;
    return h == 1 ? '1 hour ago' : '$h hours ago';
  }
  final days = diff.inDays;
  if (days == 1) return 'Yesterday';
  if (days < 7) return '$days days ago';
  if (days < 30) {
    final weeks = days ~/ 7;
    return weeks <= 1 ? 'Last week' : '$weeks weeks ago';
  }
  if (days < 365) {
    final months = days ~/ 30;
    return months <= 1 ? 'Last month' : '$months months ago';
  }
  final years = days ~/ 365;
  return years <= 1 ? 'Last year' : '$years years ago';
}
