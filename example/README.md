# Libadwaitter Demo (`example`)

Interactive showcase application for [`libadwaitter`](../README.md), demonstrating Libadwaita-styled adaptive widgets alongside native desktop, mobile, and web platform integrations.

## What It Demonstrates

* **Window & Chrome**: Custom Client-Side Decorations (`AdwHeaderBar`, `AdwWindowControls`), frameless/rounded window behavior, adaptive sidebars, and native multi-window support.
* **Adaptive Navigation & Layout**: `AdwNavigationSplitView`, `AdwOverlaySplitView`, `AdwTabView`, `AdwViewSwitcher`, `AdwCarousel`, and `AdwClamp`.
* **Controls & Preferences**: `AdwPreferencesPage`, `AdwPreferencesGroup`, `AdwActionRow`, `AdwExpanderRow`, `AdwEntryRow`, `AdwComboRow`, `AdwSpinRow`, `AdwSwitchRow`, buttons, toggles, and dialogs.
* **Theming & Accent Colors**: Light/Dark modes, high contrast, and live system accent color synchronization.
* **Native System Integrations (`AdwPortal`, `AdwMediaSession`, `AdwSystemTray`, `AdwDragAndDrop`)**:
  * Interactive system notifications and actions
  * Native System Tray & hide-to-background on close (Linux & Windows)
  * Media session controls (MPRIS on Linux, SMTC on Windows)
  * Drag & Drop, Share UI, Emoji picker, UAC/Polkit elevation, and desktop portals (file pickers, URI opening, screenshots, autostart, inhibit)

## Running the Demo

From the `example` directory:

```bash
flutter pub get
flutter run -d windows   # or -d linux, -d chrome, -d android
```

* **Linux**: Requires `dart run libadwaitter:setup` on new projects (already configured in `example/linux/runner/my_application.cc`).
* **Windows / Android / Web**: Zero-config for core features (on Windows, native Win32 secondary windows require optionally calling `LibadwaitterPluginCApiSetWindowsEngine(engine)` from the runner; otherwise `AdwSubWindowManager` falls back to in-app routes).
