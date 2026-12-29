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

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import 'src/bridges/adw_native_desktop_settings_bridge.dart';
import 'src/bridges/adw_native_style_bridge.dart';
import 'src/bridges/adw_native_text_platform_bridge.dart';
import 'src/bridges/adw_native_window_controller.dart';
import 'src/bridges/adw_native_windowing_stub.dart'
    if (dart.library.io) 'src/bridges/adw_native_windowing_io.dart';

export 'package:adwaitter/adwaitter.dart';
export 'src/adw_drag_drop.dart';
export 'src/adw_file_actions.dart';
export 'src/adw_media_session.dart';
export 'src/adw_portal.dart';
export 'src/adw_pty.dart';
export 'src/adw_storage.dart';
export 'src/adw_system_tray.dart';
export 'src/bridges/adw_native_desktop_settings_bridge.dart';
export 'src/bridges/adw_native_style_bridge.dart';
export 'src/bridges/adw_native_text_platform_bridge.dart';
export 'src/bridges/adw_native_window_controller.dart';
export 'src/views/console/adw_console.dart';
export 'src/views/document_view/adw_document.dart';
export 'src/views/files/adw_files.dart';
export 'src/views/image_viewer/adw_image_viewer.dart';
export 'src/views/media_player/adw_media_player.dart';
export 'src/views/text_editor/adw_text_editor.dart';

/// Pure-Dart plugin registrant wiring all `libadwaitter` native bridges
/// (settings, style, window CSD, desktop multi-windowing, and text/portal
/// actions) into `package:adwaitter`'s pure-UI delegates.
class LibadwaitterDartPlugin {
  static bool _registered = false;

  /// Registers all `libadwaitter` platform delegates into `adwaitter`.
  ///
  /// Invoked automatically by Flutter's generated plugin registrant on
  /// Android, Linux, Windows, and Web.
  static void registerWith([Object? registrar]) {
    if (_registered) return;
    _registered = true;

    if (!kIsWeb) {
      AdwDesktopSettings.delegate ??= AdwNativeDesktopSettingsDelegate();
      AdwStyleManager.delegate ??= AdwNativeStyleDelegate();
      AdwWindowController.defaultFactory ??=
          AdwNativeWindowController.createDefault;
      AdwSubWindowManager.nativeWindowingDelegate ??=
          createAdwNativeWindowingDelegate();
    }
    AdwTextSelectionControls.platformDelegate ??=
        AdwNativeTextPlatformDelegate();
  }

  /// Idempotently ensures all `libadwaitter` bridges are registered.
  static void ensureInitialized() => registerWith();

  /// Resets plugin registration state and registered delegates for tests.
  @visibleForTesting
  static void resetForTesting() {
    _registered = false;
    // ignore: invalid_use_of_visible_for_testing_member
    AdwDesktopSettings.resetForTesting(clearDelegate: true);
    // ignore: invalid_use_of_visible_for_testing_member
    AdwStyleManager.resetForTesting(clearDelegate: true);
    AdwWindowController.defaultFactory = null;
    // ignore: invalid_use_of_visible_for_testing_member
    AdwNativeWindowController.resetForTesting();
    AdwSubWindowManager.nativeWindowingDelegate = null;
    AdwTextSelectionControls.platformDelegate = null;
  }
}
