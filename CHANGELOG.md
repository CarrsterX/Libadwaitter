## 1.0.0-alpha.31

- **Tabs & Universal Views**: Added live vector `thumbnailBuilder` implementations for `AdwFileView`, `AdwTextEditorView`, `AdwConsoleView`, and the `Tab View` demo window.
- **Files & Actions**: Added executable detection with Run submenu (normal, admin/runas filter, terminal), sidebar context menus/icons, and mouse back/forward navigation.
- **Linux & Windows Bridges**: Fixed Linux symlinked Nautilus extensions/scripts validation and D-Bus flush on `--activate`; intercepted hide-on-close before Flutter's GTK handler and added symbolic tray icon support on Linux; eliminated Windows window-open flicker and guarded the main HWND during tray hide/restore.
- **Android**: Fixed `MediaChannel.onCustomAction` override for Kotlin 2 and migrated `android/build.gradle` to Built-in Kotlin (no KGP warnings).
- **Example & Audit**: Moved remaining native bridges out of UI code, resolved audit issues, hardened runners, aligned carousel/buttons/boxed lists/view switcher/about dialog with `adwaita-1-demo`, and formatted the codebase with `dart format`.
- Bumped `adwaitter` dependency to `^1.0.0-alpha.31`.

## 1.0.0-alpha.30

- **Windowing**: Updated universal views to use `AdwSubWindowHandle.isNativeWindow` instead of internal `windowController`, and explicitly opted into `AdwApplication(enableNativeWindowing: true)` in `example/lib/main.dart`.
- **Linux D-Bus & Settings**: Added `accent-color` support from `org.freedesktop.portal.Settings` (`org.freedesktop.appearance`) in `style_bridge.cc` and `GtkSettings` `gtk-overlay-scrolling` fallback in `settings_bridge.cc`.
- **Files & Universal Views**: Added batch rename, multi-select operations, cut icon feedback, DnD fixes, and full `en`/`es` localization for New Folder/Rename dialogs; refreshed tab bodies when `cutItemPaths` changes; reused `AdwDrilldownMenu`, `AdwSearchResultsView`, `AdwPopoverMenuItem`, and `AdwChevronPainter` from `adwaitter`; used platform-aware shortcut labels (`adwFormatShortcut`) and added label builders in image viewer and text editor views; added `{@category Universal Views}` tags.
- **Web & Example**: Guarded `dart:io` imports for Web, moved demo widget icons to `example/lib/demo_icons.dart`, removed dead `_AccentSwatch`, and aligned `buttons_page.dart` with `AdwSplitButton.label: String?`.
- **CI**: Fixed `verify` workflow with `flutter pub get --no-example` and formatted `adw_file_view_controller.dart`.
- Bumped `adwaitter` dependency to `^1.0.0-alpha.30`.

## 1.0.0-alpha.29

- Added native file actions bridges (`AdwFileActions`) for Linux (desktop actions, KDE Connect/service menus, drill-down context menus) and Windows (context actions, modern Share Sheet, cross-platform shortcuts).
- Integrated native OS "Open With" dialogs on Linux and Windows (including fixing `IAssocHandler::Invoke` on Windows) and Android share support.
- Updated `AdwFileHeaderBar` to display the circular `AdwWindowControlButton` close button on the right in wide/landscape non-native sub-windows (Web, mobile landscape) while preserving the back arrow in narrow/portrait mobile layouts.
- Localized the `Devices` section, drive status labels, and `Create Shortcut` action in `AdwFileView` (`en`/`es`).
- Added a Google Play Protect note to the Android release body in `.github/workflows/release.yml`.
- Moved experimental system icon bridge and Android Material/Cupertino icon themes to the `experimental/system-icons` branch.
- Bumped `adwaitter` dependency to `^1.0.0-alpha.29`.

## 1.0.0-alpha.28

- Added **Restore from Trash** support (`AdwFileBackend.restoreFromTrash`, `AdwFileViewController.restoreFromTrash`, `AdwFileViewLabels.restoreFromTrashLabel`) for Linux (FreeDesktop `.trashinfo`) and Windows (Recycle Bin via `Shell.Application`), with context menu support inside `trash:///`.
- Fixed `AdwFileView` permanent-delete confirmation flow inside `trash:///` so items are no longer re-trashed.
- Preserved scroll position, valid selection keys, and avoided redundant loading spinner resets when refreshing the same directory in `AdwFileViewController.navigateTabTo`.
- Included Windows fixes for `file://` URI conversion before `ShellExecuteW` in `OpenUri`, initial focus, hidden Win32 file filtering, WSL drives, native Recycle Bin integration, and completed menu localizations.
- Changed Linux demo release CI runners in `.github/workflows/release.yml` to `ubuntu-22.04` and `ubuntu-22.04-arm` for GLib/glibc compatibility on Debian 12 / Crostini.
- Formatted `adw_storage_io.dart`, `adw_file_backend_io.dart`, `adw_file_dialogs.dart`, and `adw_file_sidebar.dart`.
- Bumped `adwaitter` dependency to `^1.0.0-alpha.28`.

## 1.0.0-alpha.27

- Migrated all 6 universal views (`AdwConsoleView`, `AdwFileView`, `AdwTextEditorView`, `AdwImageViewer`, `AdwDocumentView`, `AdwNowPlayingView`) to the public `AdwShortcutScope` atom from `adwaitter`.
- Exposed typed shortcut configuration classes (`AdwConsoleShortcuts`, `AdwFileViewShortcuts`, `AdwTextEditorShortcuts`, `AdwImageViewerShortcuts`, `AdwDocumentViewShortcuts`, `AdwMediaPlayerShortcuts`) allowing callers to keep platform defaults, replace bindings, or pass `null` to disable any default shortcut alongside `extraShortcuts`.
- Added `Ctrl+Shift+T`, `Ctrl+Shift+O`, `Ctrl+Shift+W`, and zoom shortcuts (`Ctrl+=`/`+`/`-`/`0`, numpad variants) to `AdwConsoleView`.
- Fixed `AdwImageViewerController.resetZoom()` so zoom reset always notifies listeners and resets the view transform even when `_zoom` was already `1.0`.
- Documented the 3-level keyboard shortcuts and focus architecture in `README.md`.
- Bumped `adwaitter` dependency to `^1.0.0-alpha.27`.

## 1.0.0-alpha.26

- Added Copy, Cut, and Paste file clipboard support in `AdwFileView` (`Ctrl+C`, `Ctrl+X`, `Ctrl+V` and context menus) with native bridges for Linux (`x-special/gnome-copied-files`), Windows (`CF_HDROP`), and Android (`ClipboardManager`).
- Fixed Android `.apk` installer launching in `PortalChannel.kt` (explicit MIME type, `canRequestPackageInstalls()` check opening `ACTION_MANAGE_UNKNOWN_APP_SOURCES`, and `<queries>` intent).
- Localized `AdwFileView` context/view-options menus (`en`/`es`) and added `extraShortcuts` + `Focus(autofocus: true)` across universal views (`Ctrl+T` / `Ctrl+W` in `AdwFileView`).
- Bumped `adwaitter` dependency to `^1.0.0-alpha.26`.

## 1.0.0-alpha.25

- Fixed Android Split-Screen `SafeArea` in `StyleChannel.kt` so top-pane headers respect the status bar while desktop/freeform windows omit extra top padding.
- Fixed `AdwFileView` `PopScope` active tab tracking and removed redundant `overviewOpen` interception now handled by `AdwTabOverview`.
- Added `AdwDropTarget` drag-and-drop support to `AdwFileSidebar` (`Places` and mounted `Devices`).
- Fixed `AdwMediaVolumeButton` popover alignment with Linux CSD `getViewOrigin` support in `window_bridge.cc`.
- Moved Android DnD/switch haptics to pure Dart `HapticFeedback` and switched `AdwDragSource` on mobile to `onLongPressStart` for immediate hold-to-drag feedback.
- Exposed `AdwDragAndDrop.isSupported`, `AdwDragAndDrop.supportsExternalDragOut`, and `AdwSystemTray.isSupported`.
- Added `-march=x86-64 -mtune=generic` baseline flags (`linux/CMakeLists.txt`, `example/linux/CMakeLists.txt`, `bin/setup.dart`), ISA verification in CI, and Linux/Windows ARM64 release builds.
- Added localized `ProgressBarPage` (`en`/`es`) showcase in the demo app and bumped `adwaitter` dependency to `^1.0.0-alpha.25`.

## 1.0.0-alpha.24

- Fixed Android release navigation freeze caused by duplicate `GlobalKey` in `AdwNavigationSplitView`.
- Fixed Android `Directory.watch()` assertion crash, `openUri` `LibadwaitterFileProvider` integration, and limited storage access banner with instant resume reload.
- Added `AdwSearchBar` reusable results mode, `AdwConsoleView` tab support with mobile `AdwTabBottomBar`, and `TabViewDemoWindow` mobile bottom bar.
- Completed Spanish localizations across `Boxed Lists`, `Toggle Groups`, `Buttons`, `Notifications`, `Files`, and `Document Viewer`.

## 1.0.0-alpha.23

* **Document Viewer (`AdwDocumentView`)**: Aligned with GNOME's native Document Viewer using `AdwOverlaySplitView` as root, flat `AdwToolbarView` header, floating circular OSD zoom controls (`1:1`, `+`, `-`), unified sidebar headerbar with search and open-document buttons, and bottom icon-only mode switcher.
* **Demo App Localization**: Completed English/Spanish (`en`/`es`) localization across `example/` (including `About`, `Legal`, `What's New`, `Preferences`, `Shortcuts`, and system subwindows).
* Bumped `adwaitter` dependency to `^1.0.0-alpha.23`.

## 1.0.0-alpha.22

* **Dialogs Demo**: Restored `AlertDialogPage` (`Navigator.of(context, rootNavigator: true).pop()`, original button sizing, icons, and response toasts) and `AboutDialogPage` (original icon, `Run Demo` button, and full `showAdwAboutDialog` content).
* Bumped `adwaitter` dependency to `^1.0.0-alpha.22`.

## 1.0.0-alpha.21

* **Universal Views & FDD Architecture**: Completed and atomized `AdwImageViewer` (dynamic zoom-to-carousel handoff), `AdwMediaPlayerSheet` / `AdwNowPlayingView` (bottom-sheet queue drawer with vertical drag-to-hide and volume popover), and `AdwDocumentView` (TOC/Pages sidebar with mobile header toggle fix, auto-scroll to active item, and Markdown-only fallback toast).
* **Mobile Edge-to-Edge & Demo App**: Aligned `AdwConsoleView`, `AdwFileView`, `AdwTextEditorView`, `AdwImageViewer`, `AdwDocumentView`, `AdwMediaPlayerSheet`, and `example/` demo pages with universal `AdwToolbarView` / `adwBottomSystemInset` edge-to-edge behavior.
* Bumped `adwaitter` dependency to `^1.0.0-alpha.21`.

## 1.0.0-alpha.20

* **Nautilus-Style File Explorer Demo (`Files`)**: Added cross-platform `FileExplorerPage` across Linux, Windows, Android (with `MANAGE_EXTERNAL_STORAGE` access flow and hierarchical system-back navigation), and Web (virtual filesystem), featuring window-wide `AdwTabOverview`, `AdwPathBar`, `AdwItemView`, native file move Drag & Drop, animated 72° favorite star, and file picker integration.
* **Windows & Linux Platform Bridges**: Added Windows settings bridge (`settings_bridge.cpp`), Linux Wayland window icon support (`wayland_icon.cc`), high-contrast polarity sync, and hidden file attributes support on Windows.
* Bumped `adwaitter` dependency to `^1.0.0-alpha.20`.

## 1.0.0-alpha.19

* **Linux / KWin CSD & Notifications**: Used compact CSD shadow margin with a corner-shadow atlas (`bin/setup.dart`, `my_application.cc`, `window_bridge.cc`) and added KDE symbolic/header notification icon support (`portal_bridge.cc`), plus Web app notification icon support (`adw_portal_web.dart`).
* **Documentation**: Updated `README.md` with per-platform integration details.
* Bumped `adwaitter` dependency to `^1.0.0-alpha.19`.

## 1.0.0-alpha.18

* Implemented native Windows 11 Snap Layouts bridge in `WindowBridge` (`windows/src/window/window_bridge.cpp`).
* Added persistent Android release signing, monotonic release build numbers, and Windows/Linux/Demo version metadata across CI workflows (`release.yml`, `pages.yml`).
* Bumped `adwaitter` dependency to `^1.0.0-alpha.18`.

## 1.0.0-alpha.17

* Hardened Linux GTK3 CSD handling for KDE/KWin and attached CSD titlebar to subwindows before realize (`bin/setup.dart`, `example/linux/runner/my_application.cc`, `linux/src/window/window_bridge.cc`).
* Bumped `adwaitter` dependency to `^1.0.0-alpha.17`.

## 1.0.0-alpha.16

* Updated Windows `WindowBridge` (`window_bridge.cpp`) and CI portable Windows `.exe` packaging (`release.yml`).
* Bumped `adwaitter` dependency to `^1.0.0-alpha.16`.

## 1.0.0-alpha.15

* **Full Native Windows Support (`Win32` / `WinRT`)**: Added zero-config `LibadwaitterPlugin` Windows bridges for frameless CSD / DWM rounded corners, dark/Mica titlebar & multi-window (`WindowBridge`), system accent color & high-contrast sync (`StyleBridge`), Toast notifications with symbolic icon & `.ico` resolution (`NotificationService`), SMTC media controls (`SmtcBridge`), bidirectional OLE Drag & Drop (`DndBridge`), Windows Share UI (`ShareService`), Emoji Panel (`EmojiBridge`), UAC elevation & process runner (`ElevationService` / `ProcessRunner`), System Tray with native Win32 context menus & hide-to-tray (`TrayBridge`), and secondary desktop portals (`SystemPortalService`: `openUri`, `openFiles`, `saveFile`, `requestBackground`, `requestCamera`, `takeScreenshot`, `inhibit`/`uninhibit`).
* **Startup, Permissions & Documentation**: Fixed Windows initial window visibility and white startup flash, aligned `AdwPortal.requestNotificationPermission` as a non-intrusive status check on Windows, and updated `README.md` and `example/README.md` with Windows zero-config documentation.

## 1.0.0-alpha.14

* **Native GTK3 CSD & Fast-Path Draw (Linux)**: Replaced manual `gdk_window_set_shadow_width` with native GTK3 CSD decoration extents (`.libadwaitter-csd`) and a fast-path `window_draw_cb` across `my_application.cc`, `bin/setup.dart`, and `window_bridge.cc`, eliminating 60 Hz Wayland idle CPU loops (`0.0%` idle CPU) and cutting GTK3 main-thread CPU during 60 FPS animations by ~43%.
* **Web Portal, Demo & Dependency Updates**: Added Web portal file-picker support (`adw_portal_web.dart`), added the new-tab button next to `AdwTabButton` in narrow Tab View mode, marked alpha/beta GitHub releases as pre-releases in `release.yml`, and bumped `adwaitter` to `^1.0.0-alpha.14`.

## 1.0.0-alpha.13

* **Symbolic Notification Icons**: Added `com.carrster.libadwaitter.notification_icon` `<meta-data>` resolution on Android (`PortalChannel` / `MediaChannel`) and default `<app-id>-symbolic` icon fallback on Linux (`portal_bridge.cc`), plus bundled `hicolor` symbolic/scalable icons in the `.AppImage` package.
* **Demo & Dependency Updates**: Removed local `AdwToastOverlay` wrappers in system demo pages, unified `AdwStatusPage` icons to `128px`, cached notification permission status, and bumped `adwaitter` to `^1.0.0-alpha.13`.

## 1.0.0-alpha.12

* Updated `adwaitter` dependency to `^1.0.0-alpha.12` (landscape dialog fix, `AdwCarousel` `allowLongSwipes` fix, and `72px` mobile Web edge safe-zone).
* Added `overscroll-behavior-x: none` in `example/web/index.html` and documented mobile Web browser edge-gesture limitations in `README.md`.

## 1.0.0-alpha.11

* **Full Paginated `dartdoc` Documentation**: Added `dartdoc_options.yaml` with 3 topic categories (`Desktop Portals`, `Drag & Drop`, `Media & System Tray`), topic guides under `doc/`, and 100% public API documentation across `AdwPortal`, `AdwDragAndDrop`, `AdwMediaSession`, and `AdwSystemTray` (0 warnings, 0 errors on `dart doc --validate-links`).
* Updated `README.md` links to canonical HTTPS URLs for `pub.dev` compatibility and bumped `adwaitter` dependency to `^1.0.0-alpha.11`.
* Polished `Adwaitter Demo` style classes popover arrow positioning (`AdwPopoverArrowSide.top`).

## 1.0.0-alpha.10

* Fixed `README.md` showcase GIF URLs to use absolute `raw.githubusercontent.com` links so they render reliably on `pub.dev`.

## 1.0.0-alpha.9

* **Unified Native Plugin Architecture**: Moved the modular FDD Android Kotlin plugin (`LibadwaitterPlugin` with `StyleChannel`, `SettingsChannel`, `DndChannel`, `PortalChannel`, `MediaChannel`, `TextActionsChannel`, and `LibadwaitterFileProvider`) into `libadwaitter`, making `libadwaitter` the single source of native Linux & Android system bridges while `adwaitter` remains 100% pure Flutter UI.
* **Outgoing Drag & Drop**: Added bidirectional native Drag & Drop (`AdwDragAndDrop.startDrag` + `AdwDragSource`) on Linux GTK3 and Android (`startDragAndDrop`), with a Nautilus-style file tile demo in `Adwaitter Demo`.
* **Android 14+ Contrast & Animator Scale**: Added two-level Android 14+ `UiModeManager.getContrast()` + `high_text_contrast_enabled` and `Settings.Global.ANIMATOR_DURATION_SCALE` bridges.
* **Tests & Showcase**: Added root smoke test, `AdwaitaDemoApplication` test, and native platform integration GIFs in `README.md`.

## 1.0.0-alpha.8

* Added official Web and WebAssembly (WASM) platform support (`flutter_web_plugins` and `LibadwaitterDartPlugin.registerWith`).
* Added Web/WASM bridges (`dart:js_interop`) for Notifications (`Web Notifications API`), Media Session (`MediaSession` with `setPositionState` and `±10s` seek), Drag & Drop, OpenURI, and Share.
* Gated Linux-only and Android-only features cleanly in `Adwaitter Demo` when running on Web.

## 1.0.0-alpha.7

* Refactored all Linux native bridges into a modular Feature-Driven Design (FDD) Flutter Linux plugin (`LibadwaitterPlugin` under `linux/src/`) so new bridges are compiled and registered automatically without duplicating C++ code in `my_application.cc`.
* Reduced `example/linux/runner/my_application.cc` and `bin/setup.dart` template to a minimal ~180-line GTK/CSD/RGBA window shell.
* Added `AdwPortal.runCommand` (`GSubprocessLauncher`, normal and detached modes) alongside `AdwPortal.requestAdminAuthorization` and `AdwPortal.runElevated` (`pkexec`).
* Added a dedicated Linux-only **Polkit (Superuser)** demo page in `Adwaitter Demo` to test Polkit authorization, unprivileged commands, detached launches, and `pkexec`.

## 1.0.0-alpha.2

* Added native Linux GTK3/Cairo/Pango touch text magnifier popup bridge (`updateMagnifier` / `hideMagnifier`) so `100×60` @ `2.0×` magnifier popovers extend cleanly above the window edge without stealing focus.
* Added Linux system tray (`AdwSystemTray`), external drag-and-drop (`AdwDragDrop`), and native emoji font loading / picker bridges in `my_application.cc` and `dart run libadwaitter:setup`.
* Updated `Adwaitter Demo` sidebar search bar to `TextFieldTapRegion` for seamless touch selection toolbar interactions.

## 1.0.0-alpha

* Initial pre-alpha release of **Libadwaitter**, the GNOME Libadwaita 1.10+ suite for Flutter on Linux (Wayland/X11) and cross-platform UI via `adwaitter`.
* Added Linux GTK3 runner integration (`dart run libadwaitter:setup`): frameless CSD window management, drag/resize edges, minimize/maximize/fullscreen, native multi-window (`AdwSubWindow`), and 9-slice CSD drop shadows with `gdk_window_set_shadow_width`.
* Added `AdwPortal` native bridge for XDG Desktop Portals (`openUri`, `sendNotification`, `withdrawNotification`, `openFiles`, `saveFile`, `requestBackground`, `requestCamera`, `takeScreenshot`, `inhibit`, `uninhibit`, `getSandboxInfo`) with Android `openUri` support.
* Re-exports the complete `adwaitter` widget catalog and design system.
