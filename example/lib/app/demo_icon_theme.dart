import 'package:adwaitter_icons/adwaitter_icons.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
// ignore: deprecated_member_use
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

/// Icon theme choices exposed on Android in the Demo app's Theme dialog.
enum DemoIconThemeMode {
  /// Bundled GNOME Adwaita icons (`adwaitter_icons`).
  adwaitter,

  /// Google Material Icons (`Icons`).
  material,

  /// Apple Cupertino Icons (`CupertinoIcons`).
  cupertino,
}

/// Complete icon mapping layer for the Demo app, providing 100% coverage of
/// all 83 symbolic icons used across every view for both **Material Icons** and
/// **Cupertino Icons** on Android, while delegating to [AdwIconBridge] on Linux
/// and Windows.
class DemoIconTheme {
  DemoIconTheme._();

  /// Currently selected Android icon theme mode.
  static final ValueNotifier<DemoIconThemeMode> modeNotifier =
      ValueNotifier<DemoIconThemeMode>(DemoIconThemeMode.adwaitter);

  static DemoIconThemeMode get mode => modeNotifier.value;

  static set mode(DemoIconThemeMode value) {
    modeNotifier.value = value;
  }

  /// Whether the Android Material/Cupertino/Adwaitter icon picker is shown.
  static bool get isAndroidChoiceSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Complete Material Icons mapping for every XDG icon name used across the
  /// Demo app and all 6 universal `libadwaitter` views.
  static const Map<String, IconData> materialIcons = <String, IconData>{
    'accessories-text-editor-symbolic': Icons.edit_note_rounded,
    'applications-system-symbolic': Icons.settings_rounded,
    'audio-volume-high-symbolic': Icons.volume_up_rounded,
    'audio-volume-low-symbolic': Icons.volume_down_rounded,
    'audio-volume-medium-symbolic': Icons.volume_down_rounded,
    'audio-volume-muted-symbolic': Icons.volume_off_rounded,
    'audio-x-generic-symbolic': Icons.music_note_rounded,
    'camera-photo-symbolic': Icons.photo_camera_rounded,
    'camera-video-symbolic': Icons.videocam_rounded,
    'content-loading-symbolic': Icons.sync_rounded,
    'dialog-password-symbolic': Icons.lock_rounded,
    'dialog-warning-symbolic': Icons.warning_amber_rounded,
    'document-edit-symbolic': Icons.edit_rounded,
    'document-open-symbolic': Icons.folder_open_rounded,
    'document-save-symbolic': Icons.save_rounded,
    'drive-harddisk-symbolic': Icons.storage_rounded,
    'drive-optical-symbolic': Icons.album_rounded,
    'drive-removable-media-symbolic': Icons.usb_rounded,
    'edit-copy-symbolic': Icons.content_copy_rounded,
    'edit-cut-symbolic': Icons.content_cut_rounded,
    'edit-find-replace-symbolic': Icons.find_replace_rounded,
    'edit-find-symbolic': Icons.search_rounded,
    'edit-paste-symbolic': Icons.content_paste_rounded,
    'edit-redo-symbolic': Icons.redo_rounded,
    'edit-undo-symbolic': Icons.undo_rounded,
    'folder-download-symbolic': Icons.download_rounded,
    'folder-symbolic': Icons.folder_rounded,
    'format-justify-center-symbolic': Icons.format_align_center_rounded,
    'format-justify-fill-symbolic': Icons.format_align_justify_rounded,
    'format-justify-left-symbolic': Icons.format_align_left_rounded,
    'format-justify-right-symbolic': Icons.format_align_right_rounded,
    'go-down-symbolic': Icons.arrow_downward_rounded,
    'go-next-symbolic': Icons.chevron_right_rounded,
    'go-previous-symbolic': Icons.chevron_left_rounded,
    'go-up-symbolic': Icons.arrow_upward_rounded,
    'help-about-symbolic': Icons.info_outline_rounded,
    'help-contents-symbolic': Icons.help_outline_rounded,
    'image-missing-symbolic': Icons.broken_image_rounded,
    'image-x-generic-symbolic': Icons.image_rounded,
    'list-add-symbolic': Icons.add_rounded,
    'list-remove-symbolic': Icons.remove_rounded,
    'media-eject-symbolic': Icons.eject_rounded,
    'media-playback-pause-symbolic': Icons.pause_rounded,
    'media-playback-start-symbolic': Icons.play_arrow_rounded,
    'media-playback-stop-symbolic': Icons.stop_rounded,
    'media-playlist-repeat-song-symbolic': Icons.repeat_one_rounded,
    'media-playlist-repeat-symbolic': Icons.repeat_rounded,
    'media-playlist-shuffle-symbolic': Icons.shuffle_rounded,
    'media-skip-backward-symbolic': Icons.skip_previous_rounded,
    'media-skip-forward-symbolic': Icons.skip_next_rounded,
    'network-server-symbolic': Icons.dns_rounded,
    'object-rotate-left-symbolic': Icons.rotate_left_rounded,
    'object-rotate-right-symbolic': Icons.rotate_right_rounded,
    'object-select-symbolic': Icons.check_rounded,
    'open-menu-symbolic': Icons.menu_rounded,
    'pan-down-symbolic': Icons.keyboard_arrow_down_rounded,
    'phone-symbolic': Icons.smartphone_rounded,
    'preferences-system-notifications-symbolic': Icons.notifications_rounded,
    'security-high-symbolic': Icons.verified_user_rounded,
    'sidebar-show-right-symbolic': Icons.view_sidebar_rounded,
    'sidebar-show-symbolic': Icons.view_sidebar_outlined,
    'tab-new-symbolic': Icons.add_box_outlined,
    'text-x-generic-symbolic': Icons.description_rounded,
    'user-home-symbolic': Icons.home_rounded,
    'user-trash-full-symbolic': Icons.delete_rounded,
    'user-trash-symbolic': Icons.delete_outline_rounded,
    'utilities-terminal-symbolic': Icons.terminal_rounded,
    'view-conceal-symbolic': Icons.visibility_off_rounded,
    'view-fullscreen-symbolic': Icons.fullscreen_rounded,
    'view-grid-symbolic': Icons.grid_view_rounded,
    'view-list-symbolic': Icons.view_list_rounded,
    'view-more-symbolic': Icons.more_vert_rounded,
    'view-refresh-symbolic': Icons.refresh_rounded,
    'view-restore-symbolic': Icons.fullscreen_exit_rounded,
    'view-reveal-symbolic': Icons.visibility_rounded,
    'window-close-symbolic': Icons.close_rounded,
    'window-maximize-symbolic': Icons.crop_square_rounded,
    'window-minimize-symbolic': Icons.minimize_rounded,
    'window-restore-symbolic': Icons.filter_none_rounded,
    'zoom-fit-best-symbolic': Icons.fit_screen_rounded,
    'zoom-in-symbolic': Icons.zoom_in_rounded,
    'zoom-original-symbolic': Icons.center_focus_strong_rounded,
    'zoom-out-symbolic': Icons.zoom_out_rounded,
  };

  /// Complete Cupertino Icons mapping for every XDG icon name used across the
  /// Demo app and all 6 universal `libadwaitter` views.
  static const Map<String, IconData> cupertinoIcons = <String, IconData>{
    'accessories-text-editor-symbolic': CupertinoIcons.square_pencil,
    'applications-system-symbolic': CupertinoIcons.gear,
    'audio-volume-high-symbolic': CupertinoIcons.volume_up,
    'audio-volume-low-symbolic': CupertinoIcons.volume_down,
    'audio-volume-medium-symbolic': CupertinoIcons.volume_down,
    'audio-volume-muted-symbolic': CupertinoIcons.volume_mute,
    'audio-x-generic-symbolic': CupertinoIcons.music_note,
    'camera-photo-symbolic': CupertinoIcons.camera,
    'camera-video-symbolic': CupertinoIcons.videocam,
    'content-loading-symbolic': CupertinoIcons.arrow_2_circlepath,
    'dialog-password-symbolic': CupertinoIcons.lock,
    'dialog-warning-symbolic': CupertinoIcons.exclamationmark_triangle,
    'document-edit-symbolic': CupertinoIcons.pencil,
    'document-open-symbolic': CupertinoIcons.folder_open,
    'document-save-symbolic': CupertinoIcons.tray_arrow_down,
    'drive-harddisk-symbolic': CupertinoIcons.archivebox,
    'drive-optical-symbolic': CupertinoIcons.circle_grid_hex,
    'drive-removable-media-symbolic': CupertinoIcons.floppy_disk,
    'edit-copy-symbolic': CupertinoIcons.doc_on_doc,
    'edit-cut-symbolic': CupertinoIcons.scissors,
    'edit-find-replace-symbolic': CupertinoIcons.doc_text_search,
    'edit-find-symbolic': CupertinoIcons.search,
    'edit-paste-symbolic': CupertinoIcons.doc_on_clipboard,
    'edit-redo-symbolic': CupertinoIcons.arrow_uturn_right,
    'edit-undo-symbolic': CupertinoIcons.arrow_uturn_left,
    'folder-download-symbolic': CupertinoIcons.arrow_down_circle,
    'folder-symbolic': CupertinoIcons.folder,
    'format-justify-center-symbolic': CupertinoIcons.text_aligncenter,
    'format-justify-fill-symbolic': CupertinoIcons.text_justify,
    'format-justify-left-symbolic': CupertinoIcons.text_alignleft,
    'format-justify-right-symbolic': CupertinoIcons.text_alignright,
    'go-down-symbolic': CupertinoIcons.arrow_down,
    'go-next-symbolic': CupertinoIcons.chevron_right,
    'go-previous-symbolic': CupertinoIcons.chevron_left,
    'go-up-symbolic': CupertinoIcons.arrow_up,
    'help-about-symbolic': CupertinoIcons.info,
    'help-contents-symbolic': CupertinoIcons.question_circle,
    'image-missing-symbolic': CupertinoIcons.exclamationmark_square,
    'image-x-generic-symbolic': CupertinoIcons.photo,
    'list-add-symbolic': CupertinoIcons.add,
    'list-remove-symbolic': CupertinoIcons.minus,
    'media-eject-symbolic': CupertinoIcons.eject,
    'media-playback-pause-symbolic': CupertinoIcons.pause_fill,
    'media-playback-start-symbolic': CupertinoIcons.play_fill,
    'media-playback-stop-symbolic': CupertinoIcons.stop_fill,
    'media-playlist-repeat-song-symbolic': CupertinoIcons.repeat_1,
    'media-playlist-repeat-symbolic': CupertinoIcons.repeat,
    'media-playlist-shuffle-symbolic': CupertinoIcons.shuffle,
    'media-skip-backward-symbolic': CupertinoIcons.backward_end_fill,
    'media-skip-forward-symbolic': CupertinoIcons.forward_end_fill,
    'network-server-symbolic': CupertinoIcons.globe,
    'object-rotate-left-symbolic': CupertinoIcons.rotate_left,
    'object-rotate-right-symbolic': CupertinoIcons.rotate_right,
    'object-select-symbolic': CupertinoIcons.check_mark,
    'open-menu-symbolic': CupertinoIcons.line_horizontal_3,
    'pan-down-symbolic': CupertinoIcons.chevron_down,
    'phone-symbolic': CupertinoIcons.device_phone_portrait,
    'preferences-system-notifications-symbolic': CupertinoIcons.bell,
    'security-high-symbolic': CupertinoIcons.shield,
    'sidebar-show-right-symbolic': CupertinoIcons.sidebar_right,
    'sidebar-show-symbolic': CupertinoIcons.sidebar_left,
    'tab-new-symbolic': CupertinoIcons.plus_square,
    'text-x-generic-symbolic': CupertinoIcons.doc_text,
    'user-home-symbolic': CupertinoIcons.home,
    'user-trash-full-symbolic': CupertinoIcons.trash_fill,
    'user-trash-symbolic': CupertinoIcons.trash,
    'utilities-terminal-symbolic': CupertinoIcons.chevron_left_slash_chevron_right,
    'view-conceal-symbolic': CupertinoIcons.eye_slash,
    'view-fullscreen-symbolic': CupertinoIcons.fullscreen,
    'view-grid-symbolic': CupertinoIcons.square_grid_2x2,
    'view-list-symbolic': CupertinoIcons.list_bullet,
    'view-more-symbolic': CupertinoIcons.ellipsis_vertical,
    'view-refresh-symbolic': CupertinoIcons.refresh,
    'view-restore-symbolic': CupertinoIcons.fullscreen_exit,
    'view-reveal-symbolic': CupertinoIcons.eye,
    'window-close-symbolic': CupertinoIcons.xmark,
    'window-maximize-symbolic': CupertinoIcons.square,
    'window-minimize-symbolic': CupertinoIcons.minus,
    'window-restore-symbolic': CupertinoIcons.square_on_square,
    'zoom-fit-best-symbolic': CupertinoIcons.arrow_up_left_arrow_down_right,
    'zoom-in-symbolic': CupertinoIcons.zoom_in,
    'zoom-original-symbolic': CupertinoIcons.viewfinder,
    'zoom-out-symbolic': CupertinoIcons.zoom_out,
  };

  /// Installs the global icon resolver for the Demo app.
  static void install() {
    if (AdwSystemIcons.isSupported) {
      AdwIcon.systemResolver = (
        context,
        iconName, {
        size,
        color,
        required fallback,
      }) =>
          AdwIconBridge.resolveByXdgName(
            context,
            iconName,
            size: size,
            color: color,
            fallback: fallback,
          );
      AdwWindowControlButton.iconResolver = (
        context,
        iconName, {
        required size,
        required color,
        required fallback,
      }) =>
          AdwIconBridge.resolveByXdgName(
            context,
            iconName,
            size: size,
            color: color,
            fallback: fallback,
          );
      return;
    }

    if (isAndroidChoiceSupported) {
      AdwIcon.systemResolver = (
        context,
        iconName, {
        size,
        color,
        required fallback,
      }) =>
          _DemoAndroidIcon(
            iconName: iconName,
            size: size,
            color: color,
            fallback: fallback,
          );
    }
  }

  /// Resolves a file/folder entry icon in `AdwFileView`.
  static Widget resolveFileEntry(
    BuildContext context,
    AdwFileEntry entry,
    double size,
  ) {
    final adwaitterFallback = AdwFullColorIcon(
      AdwFullColorIcons.forFileName(
        entry.name,
        isDirectory: entry.isDirectory,
        isSymlink: entry.isSymlink,
      ),
      size: size,
    );

    if (AdwSystemIcons.isSupported) {
      return AdwSystemIcon.file(
        entry.path,
        isDirectory: entry.isDirectory,
        size: size,
        fallback: adwaitterFallback,
      );
    }

    if (isAndroidChoiceSupported) {
      return ValueListenableBuilder<DemoIconThemeMode>(
        valueListenable: modeNotifier,
        builder: (context, mode, _) {
          if (mode == DemoIconThemeMode.adwaitter) {
            return adwaitterFallback;
          }
          final theme = AdwTheme.of(context);
          final color = entry.isDirectory
              ? theme.colors.accentColor
              : theme.colors.foreground;
          final xdg = _xdgForEntry(entry);
          final iconData = mode == DemoIconThemeMode.material
              ? materialIcons[xdg]
              : cupertinoIcons[xdg];
          if (iconData == null) return adwaitterFallback;
          return Icon(iconData, size: size, color: color);
        },
      );
    }

    return adwaitterFallback;
  }

  static String _xdgForEntry(AdwFileEntry entry) {
    if (entry.isDirectory) return 'folder-symbolic';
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
        'image-x-generic-symbolic',
      'mp3' ||
      'flac' ||
      'ogg' ||
      'wav' ||
      'aac' ||
      'm4a' ||
      'opus' =>
        'audio-x-generic-symbolic',
      'mp4' || 'mkv' || 'webm' || 'mov' || 'avi' || 'flv' =>
        'camera-video-symbolic',
      _ => 'text-x-generic-symbolic',
    };
  }
}

class _DemoAndroidIcon extends StatelessWidget {
  final String iconName;
  final double? size;
  final Color? color;
  final Widget fallback;

  const _DemoAndroidIcon({
    required this.iconName,
    this.size,
    this.color,
    required this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DemoIconThemeMode>(
      valueListenable: DemoIconTheme.modeNotifier,
      builder: (context, mode, _) {
        if (mode == DemoIconThemeMode.adwaitter) {
          return fallback;
        }
        final iconData = mode == DemoIconThemeMode.material
            ? DemoIconTheme.materialIcons[iconName]
            : DemoIconTheme.cupertinoIcons[iconName];
        if (iconData == null) {
          return fallback;
        }
        return Icon(
          iconData,
          size: size ?? IconTheme.of(context).size ?? 16.0,
          color: color ?? IconTheme.of(context).color,
        );
      },
    );
  }
}
