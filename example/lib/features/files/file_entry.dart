import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:libadwaitter/libadwaitter.dart';

/// Resolves the appropriate full-color GNOME Adwaita icon for [entry].
AdwFullColorIconData iconForEntry(AdwFileEntry entry) {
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
