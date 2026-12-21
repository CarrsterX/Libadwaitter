/// Pure Dart & Flutter suite for GNOME Libadwaita on Linux, Windows, Android, and Web.
///
/// Re-exports the complete `package:adwaitter/adwaitter.dart` UI widget and
/// design system library and adds native OS integration bridges:
///
/// * **Desktop Portals** ([AdwPortal]): XDG Desktop Portals, notifications,
///   sandbox detection, and Polkit command execution.
/// * **Drag & Drop** ([AdwDragAndDrop], [AdwDropTarget], [AdwDragSource]):
///   External file/text drag-and-drop across Linux GTK3, Windows OLE, Android,
///   and Web.
/// * **Media Session** ([AdwMediaSession]): MPRIS2 (Linux), Android
///   `MediaSession`, and Web Media Session API integration.
/// * **System Tray** ([AdwSystemTray]): Desktop system tray icon
///   (Linux StatusNotifierItem / AppIndicator, Windows Shell_NotifyIconW)
///   and background-mode window support.
/// * **PTY, Storage & Universal Views** ([AdwPty], [AdwStorage], [AdwConsoleView],
///   [AdwFileView], [AdwTextEditorView], [AdwImageViewer],
///   [AdwMediaPlayerSheet], [AdwDocumentView]): Ready-to-use, atomically
///   composed GNOME views built over `adwaitter` primitives.
///
/// ## Quick Start
///
/// ```dart
/// import 'package:flutter/widgets.dart';
/// import 'package:libadwaitter/libadwaitter.dart';
///
/// void main() {
///   runApp(
///     const AdwApplication(
///       title: 'My GNOME App',
///       home: AdwWindow(
///         headerBar: AdwHeaderBar(
///           titleWidget: AdwWindowTitle(title: 'My GNOME App'),
///         ),
///         child: AdwStatusPage(title: Text('Welcome')),
///       ),
///     ),
///   );
/// }
/// ```
library libadwaitter;

export 'package:adwaitter/adwaitter.dart';
export 'src/adw_drag_drop.dart';
export 'src/adw_file_actions.dart';
export 'src/adw_icon_bridge.dart';
export 'src/adw_media_session.dart';
export 'src/adw_portal.dart';
export 'src/adw_pty.dart';
export 'src/adw_storage.dart';
export 'src/adw_system_icons.dart';
export 'src/adw_system_tray.dart';
export 'src/views/console/adw_console.dart';
export 'src/views/document_view/adw_document.dart';
export 'src/views/files/adw_files.dart';
export 'src/views/image_viewer/adw_image_viewer.dart';
export 'src/views/media_player/adw_media_player.dart';
export 'src/views/text_editor/adw_text_editor.dart';

/// No-op Dart plugin registration for Android, Linux, Web, and Windows.
class LibadwaitterDartPlugin {
  /// Registers the pure-Dart side of the `libadwaitter` plugin.
  static void registerWith([Object? registrar]) {}
}
