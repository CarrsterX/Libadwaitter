import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/foundation.dart';

/// Immutable representation of a file or directory in the File Explorer demo.
@immutable
class DemoFileEntry {
  final String path;
  final String name;
  final bool isDirectory;
  final int sizeBytes;
  final DateTime? modified;
  final bool isHidden;
  final bool isSymlink;

  const DemoFileEntry({
    required this.path,
    required this.name,
    required this.isDirectory,
    this.sizeBytes = 0,
    this.modified,
    this.isHidden = false,
    this.isSymlink = false,
  });
}

/// Formats a byte count into a compact human-readable string.
String formatFileSize(int bytes) {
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
String formatModifiedDate(DateTime? dt) {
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
String formatRelativeModified(DateTime? dt) {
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

/// Resolves the appropriate full-color GNOME Adwaita icon for [entry].
AdwFullColorIconData iconForEntry(DemoFileEntry entry) {
  if (entry.isDirectory) {
    return switch (entry.name.toLowerCase()) {
      'documents' => AdwFullColorIcons.folder_documents,
      'downloads' || 'download' => AdwFullColorIcons.folder_download,
      'music' => AdwFullColorIcons.folder_music,
      'pictures' || 'dcim' => AdwFullColorIcons.folder_pictures,
      'videos' || 'movies' => AdwFullColorIcons.folder_videos,
      'projects' => AdwFullColorIcons.folder_projects,
      'templates' => AdwFullColorIcons.folder_templates,
      'public' => AdwFullColorIcons.folder_publicshare,
      'desktop' => AdwFullColorIcons.user_desktop,
      _ => AdwFullColorIcons.folder,
    };
  }

  if (entry.isSymlink) {
    return AdwFullColorIcons.inode_symlink;
  }

  final dot = entry.name.lastIndexOf('.');
  final ext = dot == -1 ? '' : entry.name.substring(dot + 1).toLowerCase();

  return switch (ext) {
    'png' ||
    'jpg' ||
    'jpeg' ||
    'gif' ||
    'webp' ||
    'bmp' ||
    'svg' ||
    'ico' =>
      AdwFullColorIcons.image_x_generic,
    'mp3' || 'flac' || 'ogg' || 'wav' || 'aac' || 'm4a' || 'opus' =>
      AdwFullColorIcons.audio_x_generic,
    'mp4' || 'mkv' || 'webm' || 'mov' || 'avi' || 'flv' =>
      AdwFullColorIcons.video_x_generic,
    'pdf' || 'doc' || 'docx' || 'odt' || 'rtf' =>
      AdwFullColorIcons.x_office_document,
    'xls' || 'xlsx' || 'ods' || 'csv' =>
      AdwFullColorIcons.x_office_spreadsheet,
    'ppt' || 'pptx' || 'odp' => AdwFullColorIcons.x_office_presentation,
    'zip' || 'tar' || 'gz' || 'xz' || 'bz2' || '7z' || 'rar' || 'zst' =>
      AdwFullColorIcons.package_x_generic,
    'html' || 'htm' || 'xml' => AdwFullColorIcons.text_html,
    'sh' ||
    'bash' ||
    'py' ||
    'dart' ||
    'js' ||
    'ts' ||
    'c' ||
    'cpp' ||
    'h' ||
    'rs' ||
    'go' ||
    'java' ||
    'kt' =>
      AdwFullColorIcons.text_x_script,
    'txt' || 'md' || 'json' || 'yaml' || 'yml' || 'toml' || 'ini' || 'log' =>
      AdwFullColorIcons.text_x_generic,
    'deb' || 'rpm' || 'flatpak' || 'apk' || 'exe' || 'appimage' =>
      AdwFullColorIcons.application_x_executable,
    'ttf' || 'otf' || 'woff' || 'woff2' => AdwFullColorIcons.font_x_generic,
    _ => AdwFullColorIcons.application_x_generic,
  };
}
