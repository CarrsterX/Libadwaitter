import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'adw_system_icons.dart';

/// Platform-aware icon descriptor mapping a single GNOME/XDG icon name to:
/// * Linux: primary Freedesktop/XDG name + ordered aliases (e.g. for KDE Breeze).
/// * Windows: Segoe Fluent Icons (Win11) / Segoe MDL2 Assets (Win10) code point.
/// * Fallback: caller-supplied widget (e.g. `adwaitter_icons` or view painter).
@immutable
class AdwIconSpec {
  /// Primary Freedesktop/XDG icon name used on Linux (`GtkIconTheme`).
  final String xdgName;

  /// Ordered fallback XDG names tried in the same native lookup when [xdgName]
  /// is absent from the active Linux icon theme (e.g. KDE Breeze).
  final List<String> xdgFallbacks;

  /// Optional Segoe Fluent Icons / Segoe MDL2 Assets glyph code point used on
  /// Windows when system icons are enabled.
  final int? windowsFluentCodePoint;

  /// Relative font-size multiplier applied to [windowsFluentCodePoint].
  ///
  /// Defaults to `1.0`. Windows caption glyphs (`ChromeClose`,
  /// `ChromeMinimize`, `ChromeMaximize`, `ChromeRestore`) fill their entire
  /// em-square and are designed for ~10px rendering inside 24px Adwaita window
  /// control circles (`10.0 / 16.0`).
  final double windowsFluentSizeScale;

  const AdwIconSpec(
    this.xdgName, {
    this.xdgFallbacks = const [],
    this.windowsFluentCodePoint,
    this.windowsFluentSizeScale = 1.0,
  });
}

/// Central Feature-Driven Design (FDD) icon bridge for `libadwaitter` apps and
/// universal views.
///
/// Every view or widget can request an icon by its Freedesktop/XDG name (or
/// through [AdwIcon.systemResolver]) and this single bridge decides whether to
/// render:
/// * The bundled fallback (`adwaitter_icons` / view `CustomPainter`) when
///   [AdwSystemIcons.mode] is [AdwSystemIconMode.adwaitter] or on unsupported
///   platforms (Android, iOS, macOS, Web).
/// * The active Linux `GtkIconTheme` icon (with XDG/KDE Breeze fallbacks).
/// * The matching Windows `Segoe Fluent Icons` / `Segoe MDL2 Assets` glyph.
class AdwIconBridge {
  AdwIconBridge._();

  static const String _windowsIconFont = 'Segoe Fluent Icons';
  static const List<String> _windowsIconFontFallback = <String>[
    'Segoe MDL2 Assets',
  ];

  /// Authoritative mapping table for all GNOME/XDG symbolic icons across Linux
  /// (including Breeze aliases) and Windows (Segoe Fluent Icons / MDL2 Assets).
  static const Map<String, AdwIconSpec> specs = <String, AdwIconSpec>{
    // Navigation & window chrome
    'go-previous-symbolic': AdwIconSpec(
      'go-previous-symbolic',
      windowsFluentCodePoint: 0xE72B,
    ),
    'go-next-symbolic': AdwIconSpec(
      'go-next-symbolic',
      windowsFluentCodePoint: 0xE72A,
    ),
    'go-up-symbolic': AdwIconSpec(
      'go-up-symbolic',
      windowsFluentCodePoint: 0xE74A,
    ),
    'go-down-symbolic': AdwIconSpec(
      'go-down-symbolic',
      windowsFluentCodePoint: 0xE74B,
    ),
    'pan-down-symbolic': AdwIconSpec(
      'pan-down-symbolic',
      xdgFallbacks: ['go-down-symbolic'],
      windowsFluentCodePoint: 0xE70D,
    ),
    'open-menu-symbolic': AdwIconSpec(
      'open-menu-symbolic',
      windowsFluentCodePoint: 0xE700,
    ),
    'view-more-symbolic': AdwIconSpec(
      'view-more-symbolic',
      windowsFluentCodePoint: 0xE712,
    ),
    'window-close-symbolic': AdwIconSpec(
      'window-close-symbolic',
      windowsFluentCodePoint: 0xE8BB,
      windowsFluentSizeScale: 10.0 / 16.0,
    ),
    'window-minimize-symbolic': AdwIconSpec(
      'window-minimize-symbolic',
      windowsFluentCodePoint: 0xE921,
      windowsFluentSizeScale: 10.0 / 16.0,
    ),
    'window-maximize-symbolic': AdwIconSpec(
      'window-maximize-symbolic',
      windowsFluentCodePoint: 0xE922,
      windowsFluentSizeScale: 10.0 / 16.0,
    ),
    'window-restore-symbolic': AdwIconSpec(
      'window-restore-symbolic',
      windowsFluentCodePoint: 0xE923,
      windowsFluentSizeScale: 10.0 / 16.0,
    ),
    'sidebar-show-symbolic': AdwIconSpec(
      'sidebar-show-symbolic',
      xdgFallbacks: ['sidebar-expand-left-symbolic', 'sidebar-collapse-symbolic'],
      windowsFluentCodePoint: 0xE8F1,
    ),
    'sidebar-show-right-symbolic': AdwIconSpec(
      'sidebar-show-right-symbolic',
      xdgFallbacks: [
        'sidebar-expand-right-symbolic',
        'sidebar-collapse-right-symbolic',
      ],
      windowsFluentCodePoint: 0xEA49,
    ),
    'tab-new-symbolic': AdwIconSpec(
      'tab-new-symbolic',
      xdgFallbacks: ['list-add-symbolic'],
      windowsFluentCodePoint: 0xE710,
    ),
    'view-fullscreen-symbolic': AdwIconSpec(
      'view-fullscreen-symbolic',
      windowsFluentCodePoint: 0xE740,
    ),
    'view-restore-symbolic': AdwIconSpec(
      'view-restore-symbolic',
      windowsFluentCodePoint: 0xE73F,
    ),

    // Actions & editing
    'list-add-symbolic': AdwIconSpec(
      'list-add-symbolic',
      windowsFluentCodePoint: 0xE710,
    ),
    'list-remove-symbolic': AdwIconSpec(
      'list-remove-symbolic',
      windowsFluentCodePoint: 0xE738,
    ),
    'object-select-symbolic': AdwIconSpec(
      'object-select-symbolic',
      windowsFluentCodePoint: 0xE73E,
    ),
    'view-refresh-symbolic': AdwIconSpec(
      'view-refresh-symbolic',
      windowsFluentCodePoint: 0xE72C,
    ),
    'view-grid-symbolic': AdwIconSpec(
      'view-grid-symbolic',
      xdgFallbacks: ['view-list-icons-symbolic'],
      windowsFluentCodePoint: 0xE80A,
    ),
    'view-list-symbolic': AdwIconSpec(
      'view-list-symbolic',
      xdgFallbacks: ['view-list-details-symbolic', 'view-list-text-symbolic'],
      windowsFluentCodePoint: 0xE8FD,
    ),
    'edit-find-symbolic': AdwIconSpec(
      'edit-find-symbolic',
      windowsFluentCodePoint: 0xE721,
    ),
    'edit-find-replace-symbolic': AdwIconSpec(
      'edit-find-replace-symbolic',
      windowsFluentCodePoint: 0xE8AB,
    ),
    'edit-copy-symbolic': AdwIconSpec(
      'edit-copy-symbolic',
      windowsFluentCodePoint: 0xE8C8,
    ),
    'edit-cut-symbolic': AdwIconSpec(
      'edit-cut-symbolic',
      windowsFluentCodePoint: 0xE8C6,
    ),
    'edit-paste-symbolic': AdwIconSpec(
      'edit-paste-symbolic',
      windowsFluentCodePoint: 0xE77F,
    ),
    'edit-undo-symbolic': AdwIconSpec(
      'edit-undo-symbolic',
      windowsFluentCodePoint: 0xE7A7,
    ),
    'edit-redo-symbolic': AdwIconSpec(
      'edit-redo-symbolic',
      windowsFluentCodePoint: 0xE7A6,
    ),
    'document-edit-symbolic': AdwIconSpec(
      'document-edit-symbolic',
      windowsFluentCodePoint: 0xE70F,
    ),
    'document-open-symbolic': AdwIconSpec(
      'document-open-symbolic',
      windowsFluentCodePoint: 0xE8E5,
    ),
    'document-save-symbolic': AdwIconSpec(
      'document-save-symbolic',
      windowsFluentCodePoint: 0xE74E,
    ),
    'view-reveal-symbolic': AdwIconSpec(
      'view-reveal-symbolic',
      xdgFallbacks: ['visibility-symbolic', 'password-show-on-symbolic'],
      windowsFluentCodePoint: 0xE890,
    ),
    'view-conceal-symbolic': AdwIconSpec(
      'view-conceal-symbolic',
      xdgFallbacks: ['password-show-off-symbolic', 'hint-symbolic'],
      windowsFluentCodePoint: 0xED1A,
    ),

    // Zoom & transform
    'zoom-in-symbolic': AdwIconSpec(
      'zoom-in-symbolic',
      windowsFluentCodePoint: 0xE8A3,
    ),
    'zoom-out-symbolic': AdwIconSpec(
      'zoom-out-symbolic',
      windowsFluentCodePoint: 0xE71F,
    ),
    'zoom-fit-best-symbolic': AdwIconSpec(
      'zoom-fit-best-symbolic',
      windowsFluentCodePoint: 0xE9A6,
    ),
    'zoom-original-symbolic': AdwIconSpec(
      'zoom-original-symbolic',
      windowsFluentCodePoint: 0xE8A3,
    ),
    'object-rotate-left-symbolic': AdwIconSpec(
      'object-rotate-left-symbolic',
      windowsFluentCodePoint: 0xE7A7,
    ),
    'object-rotate-right-symbolic': AdwIconSpec(
      'object-rotate-right-symbolic',
      windowsFluentCodePoint: 0xE7AD,
    ),

    // Text alignment
    'format-justify-left-symbolic': AdwIconSpec(
      'format-justify-left-symbolic',
      windowsFluentCodePoint: 0xE8E4,
    ),
    'format-justify-center-symbolic': AdwIconSpec(
      'format-justify-center-symbolic',
      windowsFluentCodePoint: 0xE8E3,
    ),
    'format-justify-right-symbolic': AdwIconSpec(
      'format-justify-right-symbolic',
      windowsFluentCodePoint: 0xE8E2,
    ),
    'format-justify-fill-symbolic': AdwIconSpec(
      'format-justify-fill-symbolic',
      windowsFluentCodePoint: 0xE8E1,
    ),

    // Media & audio
    'media-playback-start-symbolic': AdwIconSpec(
      'media-playback-start-symbolic',
      windowsFluentCodePoint: 0xE768,
    ),
    'media-playback-pause-symbolic': AdwIconSpec(
      'media-playback-pause-symbolic',
      windowsFluentCodePoint: 0xE769,
    ),
    'media-playback-stop-symbolic': AdwIconSpec(
      'media-playback-stop-symbolic',
      windowsFluentCodePoint: 0xE71A,
    ),
    'media-skip-backward-symbolic': AdwIconSpec(
      'media-skip-backward-symbolic',
      windowsFluentCodePoint: 0xE892,
    ),
    'media-skip-forward-symbolic': AdwIconSpec(
      'media-skip-forward-symbolic',
      windowsFluentCodePoint: 0xE893,
    ),
    'media-playlist-shuffle-symbolic': AdwIconSpec(
      'media-playlist-shuffle-symbolic',
      windowsFluentCodePoint: 0xE8B1,
    ),
    'media-playlist-repeat-symbolic': AdwIconSpec(
      'media-playlist-repeat-symbolic',
      windowsFluentCodePoint: 0xE8EE,
    ),
    'media-playlist-repeat-song-symbolic': AdwIconSpec(
      'media-playlist-repeat-song-symbolic',
      windowsFluentCodePoint: 0xE8ED,
    ),
    'media-eject-symbolic': AdwIconSpec(
      'media-eject-symbolic',
      windowsFluentCodePoint: 0xF847,
    ),
    'audio-volume-high-symbolic': AdwIconSpec(
      'audio-volume-high-symbolic',
      windowsFluentCodePoint: 0xE767,
    ),
    'audio-volume-medium-symbolic': AdwIconSpec(
      'audio-volume-medium-symbolic',
      windowsFluentCodePoint: 0xE994,
    ),
    'audio-volume-low-symbolic': AdwIconSpec(
      'audio-volume-low-symbolic',
      windowsFluentCodePoint: 0xE993,
    ),
    'audio-volume-muted-symbolic': AdwIconSpec(
      'audio-volume-muted-symbolic',
      windowsFluentCodePoint: 0xE74F,
    ),
    'audio-x-generic-symbolic': AdwIconSpec(
      'audio-x-generic-symbolic',
      xdgFallbacks: ['audio-x-generic'],
      windowsFluentCodePoint: 0xE8D6,
    ),
    'camera-photo-symbolic': AdwIconSpec(
      'camera-photo-symbolic',
      windowsFluentCodePoint: 0xE722,
    ),
    'camera-video-symbolic': AdwIconSpec(
      'camera-video-symbolic',
      windowsFluentCodePoint: 0xE714,
    ),

    // Files, places & devices
    'folder-symbolic': AdwIconSpec(
      'folder-symbolic',
      windowsFluentCodePoint: 0xE8B7,
    ),
    'folder-download-symbolic': AdwIconSpec(
      'folder-download-symbolic',
      windowsFluentCodePoint: 0xE896,
    ),
    'user-home-symbolic': AdwIconSpec(
      'user-home-symbolic',
      windowsFluentCodePoint: 0xE80F,
    ),
    'user-trash-symbolic': AdwIconSpec(
      'user-trash-symbolic',
      windowsFluentCodePoint: 0xE74D,
    ),
    'user-trash-full-symbolic': AdwIconSpec(
      'user-trash-full-symbolic',
      xdgFallbacks: ['user-trash-symbolic'],
      windowsFluentCodePoint: 0xE74D,
    ),
    'drive-harddisk-symbolic': AdwIconSpec(
      'drive-harddisk-symbolic',
      windowsFluentCodePoint: 0xEDA2,
    ),
    'drive-removable-media-symbolic': AdwIconSpec(
      'drive-removable-media-symbolic',
      windowsFluentCodePoint: 0xE88E,
    ),
    'drive-optical-symbolic': AdwIconSpec(
      'drive-optical-symbolic',
      windowsFluentCodePoint: 0xE958,
    ),
    'network-server-symbolic': AdwIconSpec(
      'network-server-symbolic',
      windowsFluentCodePoint: 0xE8CE,
    ),
    'phone-symbolic': AdwIconSpec(
      'phone-symbolic',
      windowsFluentCodePoint: 0xE8EA,
    ),
    'text-x-generic-symbolic': AdwIconSpec(
      'text-x-generic-symbolic',
      xdgFallbacks: ['text-x-generic'],
      windowsFluentCodePoint: 0xE8A5,
    ),
    'image-x-generic-symbolic': AdwIconSpec(
      'image-x-generic-symbolic',
      xdgFallbacks: ['image-x-generic'],
      windowsFluentCodePoint: 0xEB9F,
    ),
    'image-missing-symbolic': AdwIconSpec(
      'image-missing-symbolic',
      xdgFallbacks: ['image-x-generic-symbolic', 'image-x-generic'],
      windowsFluentCodePoint: 0xEB9F,
    ),

    // System, apps & status
    'utilities-terminal-symbolic': AdwIconSpec(
      'utilities-terminal-symbolic',
      windowsFluentCodePoint: 0xE756,
    ),
    'accessories-text-editor-symbolic': AdwIconSpec(
      'accessories-text-editor-symbolic',
      xdgFallbacks: ['accessories-text-editor', 'document-edit-symbolic'],
      windowsFluentCodePoint: 0xE70F,
    ),
    'applications-system-symbolic': AdwIconSpec(
      'applications-system-symbolic',
      windowsFluentCodePoint: 0xE713,
    ),
    'preferences-system-notifications-symbolic': AdwIconSpec(
      'preferences-system-notifications-symbolic',
      xdgFallbacks: ['notifications-symbolic', 'notification-active-symbolic'],
      windowsFluentCodePoint: 0xEA8F,
    ),
    'security-high-symbolic': AdwIconSpec(
      'security-high-symbolic',
      windowsFluentCodePoint: 0xEA18,
    ),
    'dialog-password-symbolic': AdwIconSpec(
      'dialog-password-symbolic',
      xdgFallbacks: ['dialog-password', 'changes-prevent-symbolic'],
      windowsFluentCodePoint: 0xE72E,
    ),
    'dialog-warning-symbolic': AdwIconSpec(
      'dialog-warning-symbolic',
      xdgFallbacks: ['dialog-warning'],
      windowsFluentCodePoint: 0xE7BA,
    ),
    'help-about-symbolic': AdwIconSpec(
      'help-about-symbolic',
      windowsFluentCodePoint: 0xE946,
    ),
    'help-contents-symbolic': AdwIconSpec(
      'help-contents-symbolic',
      windowsFluentCodePoint: 0xE897,
    ),
    'content-loading-symbolic': AdwIconSpec(
      'content-loading-symbolic',
      windowsFluentCodePoint: 0xE895,
    ),
  };

  /// Returns the [AdwIconSpec] registered for [xdgName], or a default spec
  /// using [xdgName] directly with no Windows glyph override.
  static AdwIconSpec specFor(String xdgName) {
    return specs[xdgName] ?? AdwIconSpec(xdgName);
  }

  /// Resolves a GNOME/XDG symbolic icon name through the host platform icon
  /// bridge (`GtkIconTheme` on Linux with Breeze/XDG fallbacks, `Segoe Fluent
  /// Icons` / `Segoe MDL2 Assets` on Windows), falling back cleanly to
  /// [fallback] when disabled, unavailable, or on other platforms.
  static Widget resolveByXdgName(
    BuildContext context,
    String xdgName, {
    double? size,
    Color? color,
    required Widget fallback,
  }) {
    if (!AdwSystemIcons.isSupported) {
      return fallback;
    }
    final spec = specFor(xdgName);
    final effectiveSize = size ?? IconTheme.of(context).size ?? 16.0;

    if (defaultTargetPlatform == TargetPlatform.windows &&
        spec.windowsFluentCodePoint != null) {
      return _AdwWindowsFluentIcon(
        codePoint: spec.windowsFluentCodePoint!,
        size: effectiveSize,
        fontSizeScale: spec.windowsFluentSizeScale,
        color: color,
        fallback: fallback,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.linux) {
      return AdwSystemIcon(
        spec.xdgName,
        iconFallbacks: spec.xdgFallbacks,
        size: effectiveSize,
        color: color,
        fallback: fallback,
      );
    }

    return fallback;
  }
}

class _AdwWindowsFluentIcon extends StatelessWidget {
  final int codePoint;
  final double size;
  final double fontSizeScale;
  final Color? color;
  final Widget fallback;

  const _AdwWindowsFluentIcon({
    required this.codePoint,
    required this.size,
    this.fontSizeScale = 1.0,
    this.color,
    required this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AdwSystemIconMode>(
      valueListenable: AdwSystemIcons.modeNotifier,
      builder: (context, mode, _) {
        if (mode == AdwSystemIconMode.adwaitter) {
          return fallback;
        }
        final resolvedColor = color ?? IconTheme.of(context).color;
        return SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Text(
              String.fromCharCode(codePoint),
              style: TextStyle(
                fontFamily: AdwIconBridge._windowsIconFont,
                fontFamilyFallback: AdwIconBridge._windowsIconFontFallback,
                fontSize: size * fontSizeScale,
                height: 1.0,
                color: resolvedColor,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        );
      },
    );
  }
}
