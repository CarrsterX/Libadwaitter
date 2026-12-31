# Libadwaitter

[![License: BSD-3-Clause](https://img.shields.io/badge/License-BSD_3--Clause-blue.svg)](https://github.com/CarrsterX/Libadwaitter/blob/alpha/LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Linux%20%7C%20Windows%20%7C%20Android%20%7C%20Web-blue)](https://flutter.dev)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20the%20project-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/carrster)

**Libadwaitter** is a modern, **pure Dart & Flutter** implementation of GNOME's **Libadwaita** design system and UI components, built strictly following the [GNOME Human Interface Guidelines (HIG)](https://developer.gnome.org/hig/).

Its goal is to enable Flutter developers to build native-feeling desktop applications with the visual elegance, animations, tactile feel, and layout patterns of the modern GNOME desktop (Fedora, Ubuntu, Arch, Debian), while enjoying the productivity, reactivity, and declarative paradigms of Flutter.

> **Requirements:** Flutter `>= 3.50.0`. Native multi-window uses Flutter's public multi-view APIs and embedder C APIs directly — no `flutter config --enable-windowing` flag or private `package:flutter/src/...` imports are required.
>
> **Known Issue (KDE Plasma / KWin Wayland):** Some Flutter `3.50.x` builds fail to initialize the OpenGL context on secondary windows under KDE/KWin Wayland (`Failed to setup compositor shaders, unable to make OpenGL context current`), causing child windows to render transparent. **Flutter `3.50.1`** works reliably on both GNOME and KDE Plasma.
>
> **Support for Apple Devices:** Help fund a MacBook Pro on [Ko-fi](https://ko-fi.com/carrster) to build, test, and maintain native macOS & iOS support for Libadwaitter.

---

## 🖥️ Native Platform Integrations Showcase

`Libadwaitter` extends [`adwaitter`](https://github.com/CarrsterX/Adwaitter) with native **Linux (GTK3/Wayland)**, **Windows (Win32/WinRT)**, **Android (Kotlin)**, and **Web / WASM (`dart:js_interop`)** system bridges — zero third-party packages required:

### Native Multi-Window & Client-Side Decorations (CSD)

![Libadwaitter Multi-Window](https://raw.githubusercontent.com/CarrsterX/Libadwaitter/alpha/doc/screenshots/libadwaitter_multi_window.gif)

### Native Desktop Notifications (`AdwPortal`)

![Libadwaitter Notifications](https://raw.githubusercontent.com/CarrsterX/Libadwaitter/alpha/doc/screenshots/libadwaitter_notifications.gif)

### MPRIS2 & Media Session (`AdwMediaSession`)

![Libadwaitter Media Player](https://raw.githubusercontent.com/CarrsterX/Libadwaitter/alpha/doc/screenshots/libadwaitter_media_player.gif)

### System Tray / AppIndicator (`AdwSystemTray`)

![Libadwaitter System Tray](https://raw.githubusercontent.com/CarrsterX/Libadwaitter/alpha/doc/screenshots/libadwaitter_system_tray.gif)

### Bidirectional Drag & Drop & Native Linux Emoji Picker (`AdwDragAndDrop`)

![Libadwaitter Drag and Drop and Emoji Picker](https://raw.githubusercontent.com/CarrsterX/Libadwaitter/alpha/doc/screenshots/libadwaitter_dnd_and_emoji.gif)

### Polkit Privileged Execution (`AdwPortal`)

![Libadwaitter Polkit](https://raw.githubusercontent.com/CarrsterX/Libadwaitter/alpha/doc/screenshots/libadwaitter_polkit.gif)

---

## 🏛️ Upstream Credits & Acknowledgments

This project is directly inspired by and builds upon the incredible work of the **GNOME** community and foundation. All upstream GNOME projects are hosted and maintained on **GitLab**:

* **[GNOME Project](https://www.gnome.org/)**: The premier free software desktop environment for GNU/Linux and UNIX.
* **[Libadwaita on GitLab](https://gitlab.gnome.org/GNOME/libadwaita)**: The official building blocks and widget library for GNOME applications built with GTK4.
* **[GTK 4 on GitLab](https://gitlab.gnome.org/GNOME/gtk)**: The foundational UI toolkit for the GNOME ecosystem.
* **[Adwaita Fonts on GitLab](https://gitlab.gnome.org/GNOME/adwaita-fonts)**: The official contemporary typeface family (`Adwaita Sans` and `Adwaita Mono`), licensed under the SIL Open Font License 1.1.
* **[Adwaita Icon Theme on GitLab](https://gitlab.gnome.org/GNOME/adwaita-icon-theme)**: The official symbolic icon set of the GNOME desktop.
* **[GNOME Human Interface Guidelines (HIG)](https://developer.gnome.org/hig/)**: The official design principles and guidelines.
* **[`win11_snap_layouts`](https://github.com/W2XiaoYu/win11_snap_layouts)** (by W2XiaoYu): Inspiration for the native Windows 11 Snap Layouts `WM_NCHITTEST` / `HTMAXBUTTON` architecture used in `WindowBridge`.

---

## ✨ Features

* **100% Pure Dart**: No C dependencies, no brittle FFI bindings. Develop and preview cross-platform on Linux, macOS, Windows, or Web.
* **Bundled Official Typography**: Includes `Adwaita Sans` and `Adwaita Mono` in assets out-of-the-box with SIL OFL 1.1 license compliance.
* **Official Palette & GNOME 47 Accent Colors**: Full Light and Dark theme stylesheets extracted from Libadwaita 1.10+, featuring the 9 official GNOME 47 accent colors (*Blue, Teal, Green, Yellow, Orange, Red, Pink, Purple, Slate*).
* **1:1 Naming with Flutter Ergonomics**: Intuitive widget naming (`AdwActionRow`, `AdwPreferencesGroup`, `AdwHeaderBar`, `AdwButton`, `AdwSwitchRow`) backed by standard Flutter callbacks (`onPressed`, `onChanged`, `child`).
* **Decoupled Window & CSD Management**: `AdwWindow` provides client-side decorations with 15px rounded corners, native drop-shadows, and automatic 0px square corners on maximize.
* **Native Internationalization (i18n)**: Built-in `AdwLocalizations` with English as default and extensible delegates.
* **Companion Icon Package**: Independent [`adwaitter_icons`](https://github.com/CarrsterX/Adwaitter_Icons) package so you are never forced to bundle icon sets you don't use.
* **Android Out-of-the-Box**: Automatic edge-to-edge safe areas, Android 14+ **Predictive Back**, 2-level system contrast, multi-window / Desktop Mode support, and Android 12+ Material You dynamic accent colors via `LibadwaitterPlugin` — no manual `MainActivity.kt` or `AndroidManifest.xml` edits required.

---

## 🚀 Getting Started

Add `libadwaitter` to your `pubspec.yaml`:

```yaml
dependencies:
  flutter:
    sdk: flutter
  libadwaitter: ^1.0.0-alpha
  adwaitter_icons: ^0.1.0 # Optional: official Adwaita symbolic icons
```

---

## 🌍 Platform Integrations & Setup

Each target platform implements Libadwaitter's native integrations differently. Use the matrix below for an overview, then follow the platform-specific section for setup and API details.

| Capability | Linux (GTK3 / Wayland / X11) | Windows (Win32 / WinRT / DWM) | Android (Kotlin) | Web & WASM (`dart:js_interop`) |
| :--- | :--- | :--- | :--- | :--- |
| **Setup Method** | `dart run libadwaitter:setup` | Zero-Config | Zero-Config | Zero-Config |
| **Windowing & CSD** | GTK3 CSD, 15px corners, corner-shadow atlas, multi-window | Frameless DWM, Mica/dark titlebar, Win11 Snap Layouts | Edge-to-edge, Predictive Back, Multi-Window / Desktop Mode | Browser viewport |
| **Theme & Accent Sync** | GNOME/XDG dark mode, 9 GNOME 47 accents, high contrast | Windows light/dark, system accent, high contrast | Material You dynamic accent, 2-level contrast | `prefers-color-scheme` / manual |
| **Portals & File Pickers** | XDG Desktop Portals (`openFiles`, `saveFile`, `openUri`, `share`) | Native Win32 file dialogs, `ShellExecute`, Share UI | Storage Access Framework (SAF), `FileProvider` Share Sheet | HTML5 `<input type="file">`, Blob download, Web Share / Clipboard |
| **Notifications** | FDO / XDG Portal with actions & KDE symbolic/header icons | Windows Toast notifications with actions | `POST_NOTIFICATIONS` + importance-tiered channels | Web Notifications API + favicon/touch-icon fallback |
| **Media Session** | MPRIS2 (D-Bus) | WinRT SMTC (`SystemMediaTransportControls`) | Android `MediaSession` & media notification | W3C `navigator.mediaSession` |
| **Drag & Drop** | Bidirectional GTK3 (`AdwDropTarget` / `AdwDragSource`) | Bidirectional OLE DnD | Split-screen / multi-window DnD | HTML5 `dragover` / `dragleave` / `drop` |
| **System Tray** | `StatusNotifierItem` / AppIndicator + hide-on-close | `Shell_NotifyIconW` + Win32 menu + hide-on-close | — | — |
| **Elevation & Processes** | Polkit (`pkexec` fixed path) & streaming process runner | UAC elevation & streaming process runner | — | — |
| **Text Actions & Emoji** | GTK3/Cairo/Pango touch magnifier & GTK3 Emoji Picker | Windows Emoji Panel (`Win + .`) | `ACTION_PROCESS_TEXT` & localized selection labels | Browser native |

---

### 🐧 Linux (GTK3 / Wayland / X11)

#### Setup (Automated CLI Generator)

Run the built-in CLI generator from the root of your Flutter project (ensure Linux support is enabled first with `flutter create --platforms=linux .`):

```bash
dart run libadwaitter:setup
```

This automatically configures `linux/runner/my_application.cc` with native GTK3 CSD (`15px` rounded corners, cached GTK3 corner-shadow atlas, RGBA transparency, `GTK_USE_PORTAL=1`, Wayland `app_id`), and registers all native Linux bridges (`libadwaitter/window`, `libadwaitter/settings`, `libadwaitter/style`, `libadwaitter/portal`, `libadwaitter/media`, `libadwaitter/tray`, `libadwaitter/dnd`, `libadwaitter/text_actions`). A backup (`linux/runner/my_application.cc.bak`) is created before overwriting.

**Available options:**

```bash
dart run libadwaitter:setup [options]
```

* `--title <name>`: Initial GTK window title (defaults to `pubspec.yaml` `name`).
* `--app-id <reverse.dns>`: Freedesktop/Wayland application ID (e.g. `io.github.user.myapp`) and updates `linux/CMakeLists.txt`.
* `--width <px>` / `--height <px>`: Initial window dimensions (default: `900x625`).
* `--counter`: Also generate a starter Libadwaitter counter app in `lib/main.dart`.
* `--flatpak`: Generate Flatpak manifest, `.desktop`, `.metainfo.xml`, and bundle script under `linux/packaging/flatpak/`.
* `--snap`: Generate `snap/snapcraft.yaml` with strict confinement and GNOME extension.
* `--all-packaging`: Generate both Flatpak and Snap packaging.
* `--channel <stable|beta>`: Release channel (`stable` by default).
* `--dry-run`: Preview changes without writing files.
* `--no-backup`: Skip creating `.bak` files.
* `-h`, `--help`: Show full CLI help.

#### Native Integrations

* **Windowing & CSD (`libadwaitter/window`)**: Native GTK3 Client-Side Decorations with `15px` rounded corners, cached GTK3 `corner_shadow_atlas` for clean corners on both Mutter and KWin, multi-window (`createSubWindow`), popups (`createPopupWindow`), interactive move/resize drags, and active/maximized/tiled/fullscreen state sync.
* **Appearance & Settings (`libadwaitter/style`, `libadwaitter/settings`)**: Syncs system dark mode, GNOME 47 accent colors, high-contrast mode, animation settings, window button layout (left/right), and system emoji font path.
* **XDG Desktop Portals & System (`AdwPortal`)**: File open/save dialogs, URI launching (`openUri`), Share, Flatpak/Snap sandbox detection (`getSandboxInfo` including `snapConfinement`), FDO/Portal notifications with action callbacks and KDE symbolic/header icons, session inhibit/uninhibit, background/camera/screenshot requests, native GTK3 Emoji Picker (`pickEmoji`), elevation support check (`checkElevationSupport`), Polkit authorization check (`requestAdminAuthorization` — does **not** elevate the Flutter process), and live-streaming process/privileged execution (`startCommand`, `runCommand`, `startElevated`, `runElevated` with `AdwProcessSession`, fixed `/usr/bin/pkexec` or `/bin/pkexec` path, absolute executable requirement, and `unsupported` in Flatpak/confined Snap). See [`doc/portals.md`](doc/portals.md) for the helper + `.policy` example.
* **Media Session (`AdwMediaSession`)**: Full MPRIS2 D-Bus integration (metadata, playback state, position, seek, shuffle/loop).
* **System Tray (`AdwSystemTray`)**: `StatusNotifierItem` / AppIndicator icon, dynamic menu updates, and `setHideOnClose` background window mode.
* **Drag & Drop (`AdwDragAndDrop`)**: Bidirectional GTK3 file and text drag-and-drop (`AdwDropTarget` / `AdwDragSource`).
* **Text Actions & Touch Magnifier (`libadwaitter/text_actions`)**: Native GTK3/Cairo/Pango touch text magnifier popup and localized text-action labels.

---

### 🪟 Windows (Win32 / WinRT / DWM)

#### Setup (Zero-Config; Optional Multi-Window Engine Hook)

No `dart run libadwaitter:setup` command and no manual edits to `windows/runner/*` are needed for core features. Adding `libadwaitter` automatically registers `LibadwaitterPluginCApi`. For native Win32 secondary windows (`enableNativeWindowing: true`), optionally pass the host `FlutterDesktopEngineRef` to `LibadwaitterPluginCApiSetWindowsEngine(engine)`; without it, `AdwSubWindowManager` falls back cleanly to in-app routes.

#### Native Integrations

* **Windowing, CSD & Windows 11 Snap Layouts (`libadwaitter/window`)**: Custom frameless window chrome, DWM rounded corners, dark titlebar/Mica sync, optional native Win32 multi-window (`createSubWindow`) and independent floating popup windows (`createPopupWindow` via `WS_POPUP` + `FlutterDesktopEngineCreateViewController`, matching Linux desktop behavior; falls back to in-app routes/overlays when `LibadwaitterPluginCApiSetWindowsEngine` is not wired), and move/resize drags. Native **Windows 11 Snap Layouts** (inspired by [`win11_snap_layouts`](https://github.com/W2XiaoYu/win11_snap_layouts)) work by syncing `AdwWindowControls`'s maximize button physical bounds via `setMaximizeButtonRect` while `WindowBridge` intercepts `WM_NCHITTEST` (`HTMAXBUTTON`) and `WM_NCMOUSEMOVE` to trigger the native OS flyout (toggled via `AdwWindow.windowsSnapLayouts`).
* **Appearance & Accent (`libadwaitter/style`)**: Syncs Windows light/dark mode, dynamic Windows system accent color (`getSystemDynamicAccent`), and high-contrast theme detection.
* **Portals & Services (`AdwPortal`)**: Windows Toast notifications with actions, native Open/Save file dialogs, `openUri`, Windows Share UI, Windows Emoji Panel (`pickEmoji`), elevation support check (`checkElevationSupport`), UAC authorization check (`requestAdminAuthorization` — ignores `actionId` and does **not** elevate or cache elevation for subsequent calls), live-streaming process/UAC execution (`startCommand`, `runCommand`, `startElevated`, `runElevated` with `AdwProcessSession`, requiring absolute paths and rejecting `.bat`/`.cmd` for elevated execution), session inhibit, and background/camera/screenshot requests.
* **Media Session (`AdwMediaSession`)**: WinRT System Media Transport Controls (SMTC) integration.
* **System Tray (`AdwSystemTray`)**: `Shell_NotifyIconW` tray icon, native Win32 context menu, and `setHideOnClose` background window mode.
* **Drag & Drop (`AdwDragAndDrop`)**: Bidirectional OLE file and text drag-and-drop.

---

### 🤖 Android (Kotlin)

#### Setup (Zero-Config)

No manual edits to `MainActivity.kt` or `AndroidManifest.xml` are needed for core functionality. Adding `libadwaitter` automatically bundles `LibadwaitterPlugin` and merges `POST_NOTIFICATIONS`, `VIEW`/`PROCESS_TEXT` queries, and `LibadwaitterFileProvider`. To opt into Android 14+ Predictive Back, add `android:enableOnBackInvokedCallback="true"` to `<application>` in your app's `AndroidManifest.xml`.

#### Native Integrations

* **Edge-to-Edge, Predictive Back & Multi-Window**: Automatic system navbar insets (`adwBottomSystemInset` & `AdwBottomInsetConsumer`), Android 14+ **Predictive Back** across `AdwNavigationView`, `AdwBottomSheet`, and bottom-sheet `AdwDialog`s, `isInMultiWindowMode` / Desktop Mode detection, synced native Activity window background, and switch haptics (`performSwitchHaptic`).
* **Material You & Accessibility**: Android 12+ dynamic accent color sync (`getSystemDynamicAccent`), 2-level system contrast & high-text-contrast settings, and system animator duration scale sync.
* **Portals, SAF & Notifications (`AdwPortal`)**: Storage Access Framework (`openFiles`, `saveFile`, `writeUriBytes`), Share Sheet via `LibadwaitterFileProvider`, `openUri`, runtime `POST_NOTIFICATIONS` permission requests, and importance-tiered notification channels with tap/dismiss callbacks.
* **Media Session (`AdwMediaSession`)**: Native Android `MediaSession` and media notification controls.
* **Drag & Drop (`AdwDragAndDrop`)**: Split-screen and multi-window drag-and-drop.
* **Text Actions**: `ACTION_PROCESS_TEXT` integration and localized text-selection labels.

---

### 🌐 Web & WASM (`dart:js_interop`)

#### Setup (Zero-Config + Optional `web/index.html`)

`LibadwaitterDartPlugin` works out-of-the-box with both JS and WasmGC builds — no external JavaScript files required. For the best experience in `web/index.html`:
* Add `html, body { overscroll-behavior-x: none; }` so browser swipe-back gestures don't interfere with in-app navigation.
* Include `<link rel="icon" ...>` or `<link rel="apple-touch-icon" ...>` so web notifications automatically resolve your app icon.

#### Native Integrations

* **Browser Portals (`AdwPortal`)**: Web Notifications API (with click/close callbacks and automatic favicon/apple-touch-icon fallback), Web Share API (with Clipboard fallback), HTML5 file/directory picker (`openFiles`), Blob download (`saveFileBytes`), and `openUri`.
* **Media Session (`AdwMediaSession`)**: W3C `navigator.mediaSession` metadata, artwork, position state, and media-key handlers.
* **Drag & Drop (`AdwDragAndDrop`)**: HTML5 `dragover` / `dragleave` / `drop` events routed to `AdwDropTarget`.
* **Touch Web Ergonomics**: `AdwNavigationView` reserves a `72px` safe zone on both screen edges so swipe-back never collides with browser history gestures.

---

### 🍎 macOS & iOS (Planned)

All pure-Flutter UI widgets from `adwaitter` work cross-platform on macOS and iOS. Native Cocoa/AppKit/UIKit platform bridges are planned — you can support hardware access on [Ko-fi](https://ko-fi.com/carrster).

### Component Highlights

* **Layout & Windows**: `AdwApplication`, `AdwWindow`, `AdwHeaderBar`, `AdwToolbarView`, `AdwWindowControls` (minimize, maximize, fullscreen, close), `AdwClamp`, `AdwClampScrollable`, `AdwWrapBox`, `AdwBreakpointBin`, `AdwMultiLayoutView`.
* **Navigation**: `AdwNavigationView`, `AdwNavigationSplitView`, `AdwOverlaySplitView`, `AdwSidebar` / `AdwSidebarItem`, `AdwTabView` / `AdwTabBar` / `AdwTabOverview`, `AdwViewSwitcher`, `AdwPathBar`, `AdwCarousel`.
* **Controls & Containers**: `AdwButton` (`standard`, `flat`, `suggested`, `destructive`, `pill`, `circular`, `osd`), `AdwButtonContent`, `AdwSplitButton`, `AdwToggleGroup`, `AdwEntry`, `AdwSearchBar`, `AdwDropdown`, `AdwSlider`, `AdwSwitch`, `AdwCheckbox` (`selectionMode`), `AdwRadio`, `AdwCard`, `AdwLinkedBox`, `AdwOsdSurface`, `AdwPreferencesPage`, `AdwPreferencesGroup`, `AdwActionRow`, `AdwExpanderRow`, `AdwEntryRow` / `AdwPasswordEntryRow`, `AdwComboRow`, `AdwSpinRow`, `AdwSwitchRow`, `AdwButtonRow`, `AdwStatusPage`.
* **Display & Specialized Views**: `AdwAvatar`, `AdwEmblem`, `AdwSpinner`, `AdwProgressBar`, `AdwLevelBar`, `AdwItemView`, `AdwTerminalView`, `AdwSourceView`, `AdwMarkdownView`, `AdwWaveform`, `AdwZoomView`.
* **Overlays & Dialogs**: `AdwDialog`, `AdwAlertDialog`, `AdwAboutDialog`, `AdwPreferencesDialog`, `AdwShortcutsDialog`, `AdwBottomSheet`, `AdwBanner`, `AdwToastOverlay`, `AdwPopoverSurface`, `AdwContextMenu`, `AdwTooltip`.

---

## 🧩 Pre-built Universal GNOME Views

In addition to individual UI atoms, `libadwaitter` ships **6 complete, ready-to-use GNOME views** built with atomic composition over `adwaitter` primitives. Each view exposes its own controller, `Scope`, customizable `Config`, swappable `Backend` (local I/O on desktop/mobile and in-memory fallback on Web), and reusable sub-widgets.

**Designed for full composability:** While these views work out of the box, the core philosophy of the ecosystem is that **you are never locked into a monolithic screen** — you can mix, match, or replace any sub-widget, or assemble completely new custom views from scratch using the underlying `adwaitter` atoms (`AdwTerminalView`, `AdwSourceView`, `AdwItemView`, `AdwPathBar`, `AdwZoomView`, `AdwMarkdownView`, `AdwWaveform`, etc.).

* **`AdwConsoleView`** *(GNOME Console)*: Tabbed terminal emulator built on `AdwTerminalView` and `AdwPty`, with header bar, tab overview, zoom controls, and options dialog.
* **`AdwFileView`** *(GNOME Files / Nautilus)*: Full file manager built on `AdwNavigationSplitView`, `AdwPathBar`, `AdwItemView` (list, grid, and column modes), `AdwSearchBar`, `AdwTabView`, context menus, and `AdwStorage` volume discovery.
* **`AdwTextEditorView`** *(GNOME Text Editor)*: Multi-tab code and text editor built on `AdwSourceView` with line numbers, find & replace bar, status bar, and unsaved-changes dialogs.
* **`AdwImageViewer`** *(GNOME Loupe)*: Interactive image viewer built on `AdwZoomView` with pinch/wheel zoom, rotation, floating `AdwOsdSurface` controls, and a collapsible properties sidebar.
* **`AdwMediaPlayerSheet` & `AdwNowPlayingView`** *(GNOME Music / Amberol)*: Adaptive mini-player bar and expandable `AdwBottomSheet` / now-playing view with `AdwWaveform`, `AdwSlider` seek bar, transport controls, queue panel, and `AdwMediaSession` integration.
* **`AdwDocumentView`** *(GNOME Papers / Evince)*: Document reader built on `AdwOverlaySplitView`, `AdwZoomView`, and `AdwMarkdownView`, with thumbnail/outline sidebar and in-document search.

> **Try them live:** All 6 pre-built views — alongside the full `adwaita-1-demo` widget gallery and native platform integration demos — are available to explore and test in this repository's [`example/`](https://github.com/CarrsterX/Libadwaitter/tree/alpha/example) app (**Adwaitter Demo**).

### Basic Example

```dart
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';
import 'package:adwaitter_icons/adwaitter_icons.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AdwApplication(
      title: 'My GNOME App',
      theme: AdwThemeData.light(accent: AdwAccentColor.blue),
      darkTheme: AdwThemeData.dark(accent: AdwAccentColor.blue),
      home: const SettingsPage(),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _hardwareAcceleration = true;

  @override
  Widget build(BuildContext context) {
    return AdwWindow(
      headerBar: const AdwHeaderBar(
        title: Text('Settings'),
      ),
      child: AdwPreferencesPage(
        children: [
          AdwPreferencesGroup(
            title: const Text('GENERAL'),
            description: const Text('System preferences and performance'),
            children: [
              AdwSwitchRow(
                leading: const Icon(AdwIcons.preferences_system_symbolic),
                title: const Text('Hardware Acceleration'),
                subtitle: const Text('Utilize GPU for rendering'),
                value: _hardwareAcceleration,
                onChanged: (val) => setState(() => _hardwareAcceleration = val),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
```

---

## ⌨️ Keyboard Shortcuts & Focus Architecture

Keyboard shortcuts and focus retention are organized in three layers so apps work cleanly whether built from scratch or using pre-built universal views:

1. **Apps built from scratch (`package:adwaitter/adwaitter.dart`)**
   Wrap each top-level view or screen in a **single `AdwShortcutScope`** (avoid creating a separate `Focus` node per button/action). It uses pure Flutter APIs across Linux, Windows, macOS, Android, iOS, and Web, and automatically restores focus when `AdwDialog` or `AdwPopover` closes or when the window regains focus.

   ```dart
   AdwWindow(
     headerBar: const AdwHeaderBar(
       titleWidget: AdwWindowTitle(title: 'My App'),
     ),
     child: AdwShortcutScope(
       debugLabel: 'MainView',
       bindings: {
         adwPrimaryActivator(LogicalKeyboardKey.keyN): _createNew,
         adwPrimaryActivator(LogicalKeyboardKey.keyF): _openSearch,
       },
       extraShortcuts: myCustomShortcuts,
       child: const MyContent(),
     ),
   )
   ```

   * Use `adwPrimaryActivator(...)` for `Cmd` (macOS) / `Ctrl` (everywhere else).
   * Use `addAdwZoomShortcuts(...)` to cover standard, shifted `+`, and numpad zoom keys on international layouts.
   * Use `AdwShortcutsDialog` to present keyboard shortcuts to users.

2. **Custom apps with native bridges (`package:libadwaitter/libadwaitter.dart`)**
   `libadwaitter` re-exports all of `adwaitter`, so custom views keep the exact same `AdwShortcutScope` pattern while freely adding `AdwPortal`, `AdwDragAndDrop`, `AdwMediaSession`, `AdwSystemTray`, `AdwPty`, or `AdwStorage`.

3. **Pre-built Universal GNOME Views (`libadwaitter`)**
   Every universal view already embeds `AdwShortcutScope` with GNOME/Adwaita defaults and exposes a typed `shortcuts:` configuration plus `extraShortcuts:`:
   * `AdwFileView` → `AdwFileViewShortcuts`
   * `AdwTextEditorView` → `AdwTextEditorShortcuts`
   * `AdwConsoleView` → `AdwConsoleShortcuts`
   * `AdwImageViewer` → `AdwImageViewerShortcuts`
   * `AdwDocumentView` → `AdwDocumentViewShortcuts`
   * `AdwNowPlayingView` → `AdwMediaPlayerShortcuts`

   Each slot defaults to `adwDefaultShortcut`. Pass a custom `ShortcutActivator` to **replace** a default binding, pass `null` to **disable** it, or add brand-new bindings via `extraShortcuts`:

   ```dart
   AdwFileView(
     shortcuts: const AdwFileViewShortcuts(
       newTab: SingleActivator(
         LogicalKeyboardKey.keyT,
         control: true,
         shift: true,
       ),
       toggleHidden: null, // Disables Ctrl+H
     ),
     extraShortcuts: myExtraBindings,
   )
   ```

---

## ⚠️ Known Limitations

* **Mobile Web — Browser Edge Back/Forward Gestures (Won't Fix / Browser Sandbox Limitation):** On mobile web browsers (especially Chromium/Brave/Chrome on Android 14+ and Safari on iOS), swiping from the physical left or right screen edges is reserved by the browser/OS for its own Back/Forward history transitions (including Chromium's static tab-snapshot preview and History Manipulation Intervention). Web APIs do not allow JS/CSS/WASM applications to disable, intercept, or override these browser edge gestures or receive native predictive-back progress events.
  * **Mitigation:** On touch Web, `AdwNavigationView` reserves a `72px` safe zone on both screen edges so Adwaita's swipe-back never collides with the browser's edge gesture; in-app swipe-back works smoothly when dragging from the inner area of the view, alongside the `AdwHeaderBar` back button. Native Android APK builds are unaffected and support full Android 14+ Predictive Back natively.

---

## ❤️ Support the Project

Libadwaitter is built out of passion for Linux, GNOME, and helping the Flutter community create native-feeling desktop and cross-platform apps. While this project is free and open source, any support goes a long way toward keeping development active, maintaining all platforms, and bringing native macOS & iOS support to life.

[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20the%20project-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/carrster)

---

## 📜 License

* **Library Code**: Licensed under the **BSD 3-Clause License (BSD-3-Clause)**. See [LICENSE](https://github.com/CarrsterX/Libadwaitter/blob/alpha/LICENSE) for details.
* **Typefaces (`assets/fonts/`)**: `Adwaita Sans` and `Adwaita Mono` are licensed under the **SIL Open Font License 1.1 (OFL-1.1)**. See [assets/fonts/OFL.txt](https://github.com/CarrsterX/Adwaitter/blob/alpha/assets/fonts/OFL.txt).
* **Optional GNOME Icon Assets (`adwaitter_icons`)**: Upstream GNOME Adwaita icons (`AdwaitaIcons.ttf` and `assets/fullcolor/`) remain under **LGPL-3.0-or-later OR CC-BY-SA-3.0**.

---

## 🌿 Branching & Versioning Strategy

* **`main`**: Stable releases and tags.
* **`beta`**: Pre-release testing and integration.
* **`alpha`**: Early feature-complete testing builds (e.g. `1.0.0-alpha`).
* **`dev`**: Active day-to-day development.

Releases follow semantic versioning starting from `0.x.y`, tracking upstream Libadwaita milestones:
* `0.0.x` — Bug fixes and polish
* `0.x.0` — New widgets and features
* `x.0.0` — Major releases aligned with upstream Libadwaita releases
