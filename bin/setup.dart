import 'dart:io';

/// CLI generator to configure a Flutter Linux project for Libadwaitter:
/// - Patches `linux/runner/my_application.cc` with frameless CSD, RGBA
///   transparency for rounded corners, and the native MethodChannels
///   (`libadwaitter/window`, `libadwaitter/settings`, `libadwaitter/style`).
/// - Optionally generates a starter Libadwaitter counter app in `lib/main.dart`
///   when `--counter` is passed.
///
/// Usage:
///   dart run libadwaitter:setup [options]
void main(List<String> args) {
  final options = _parseArgs(args);
  if (options.showHelp) {
    _printUsage();
    return;
  }

  final cwd = Directory.current;
  final pubspecFile = File('${cwd.path}/pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    stderr.writeln(
      'Error: pubspec.yaml not found in ${cwd.path}. Run this command from the root of your Flutter project.',
    );
    exitCode = 1;
    return;
  }

  final myAppFile = File('${cwd.path}/linux/runner/my_application.cc');
  if (!myAppFile.existsSync()) {
    stderr.writeln(
      'Error: linux/runner/my_application.cc not found.\n'
      'If Linux is not enabled in your project yet, run: flutter create --platforms=linux .',
    );
    exitCode = 1;
    return;
  }

  final resolvedTitle = options.title ?? _inferTitleFromPubspec(pubspecFile);
  final resolvedSlug = _inferSlugFromPubspec(pubspecFile);
  final resolvedAppId = options.appId ?? _inferAppId(cwd, resolvedSlug);
  final isBeta = options.channel == 'beta';
  final effectiveAppId =
      isBeta && !resolvedAppId.endsWith('.Devel') && options.flatpak
          ? '$resolvedAppId.Devel'
          : resolvedAppId;

  final renderedCpp = _renderMyApplicationCc(
    title: resolvedTitle,
    binaryName: resolvedSlug,
    width: options.width,
    height: options.height,
  );

  if (options.dryRun) {
    stdout.writeln('[dry-run] Would update: ${myAppFile.path}');
    stdout.writeln(
      '[dry-run] Title: "$resolvedTitle", default size: ${options.width}x${options.height}',
    );
    stdout.writeln(
      '[dry-run] App ID: $effectiveAppId (channel: ${options.channel})',
    );
    if (options.counter) {
      stdout.writeln(
          '[dry-run] Would generate Libadwaitter counter app in: ${cwd.path}/lib/main.dart');
    }
    if (options.flatpak) {
      stdout.writeln(
        '[dry-run] Would generate Flatpak packaging in: ${cwd.path}/linux/packaging/flatpak/',
      );
    }
    if (options.snap) {
      stdout.writeln(
        '[dry-run] Would generate Snap packaging in: ${cwd.path}/snap/snapcraft.yaml',
      );
    }
    return;
  }

  final existingCpp = myAppFile.readAsStringSync();
  final alreadyPatched = existingCpp.contains('libadwaitter-csd') ||
      existingCpp.contains('libadwaitter-root-overlay') ||
      existingCpp.contains('libadwaitter/window');
  if (options.backup &&
      !alreadyPatched &&
      !File('${myAppFile.path}.bak').existsSync()) {
    myAppFile.copySync('${myAppFile.path}.bak');
    stdout.writeln('Backup created: linux/runner/my_application.cc.bak');
  }

  myAppFile.writeAsStringSync(renderedCpp);
  stdout.writeln(
    'Configured linux/runner/my_application.cc (transparent CSD, Wayland app_id, and window/settings/style/portal channels).',
  );

  if (options.appId != null) {
    _updateCmakeApplicationId(cwd, effectiveAppId);
  }
  _ensureCmakeX8664Baseline(cwd);

  if (options.counter) {
    final mainFile = File('${cwd.path}/lib/main.dart');
    if (mainFile.existsSync() &&
        options.backup &&
        !File('${mainFile.path}.bak').existsSync()) {
      mainFile.copySync('${mainFile.path}.bak');
      stdout.writeln('Backup created: lib/main.dart.bak');
    }
    mainFile.parent.createSync(recursive: true);
    mainFile.writeAsStringSync(_renderCounterMainDart(title: resolvedTitle));
    stdout.writeln('Generated lib/main.dart with Libadwaitter counter demo.');
  }

  if (options.flatpak) {
    _writeFlatpakPackaging(
      cwd: cwd,
      appId: effectiveAppId,
      binaryName: resolvedSlug,
      title: resolvedTitle,
      channel: options.channel,
    );
  }

  if (options.snap) {
    _writeSnapPackaging(
      cwd: cwd,
      snapName: resolvedSlug.replaceAll('_', '-'),
      binaryName: resolvedSlug,
      title: resolvedTitle,
      channel: options.channel,
    );
  }

  stdout.writeln('\nReady for native development: flutter run -d linux');
  if (options.flatpak) {
    stdout.writeln(
      'To package Flatpak (${options.channel}): ./linux/packaging/flatpak/build-flatpak.sh',
    );
  }
  if (options.snap) {
    stdout.writeln('To package Snap (${options.channel}): snapcraft');
  }
}

class _SetupOptions {
  final bool showHelp;
  final bool dryRun;
  final bool counter;
  final bool backup;
  final bool flatpak;
  final bool snap;
  final String channel;
  final String? appId;
  final String? title;
  final int width;
  final int height;

  const _SetupOptions({
    required this.showHelp,
    required this.dryRun,
    required this.counter,
    required this.backup,
    required this.flatpak,
    required this.snap,
    required this.channel,
    required this.appId,
    required this.title,
    required this.width,
    required this.height,
  });
}

_SetupOptions _parseArgs(List<String> args) {
  bool showHelp = false;
  bool dryRun = false;
  bool counter = false;
  bool backup = true;
  bool flatpak = false;
  bool snap = false;
  String channel = 'stable';
  String? appId;
  String? title;
  int width = 900;
  int height = 625;

  for (int i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '-h' || arg == '--help') {
      showHelp = true;
    } else if (arg == '--dry-run') {
      dryRun = true;
    } else if (arg == '--counter') {
      counter = true;
    } else if (arg == '--no-backup') {
      backup = false;
    } else if (arg == '--flatpak') {
      flatpak = true;
    } else if (arg == '--snap') {
      snap = true;
    } else if (arg == '--all-packaging') {
      flatpak = true;
      snap = true;
    } else if (arg == '--channel' && i + 1 < args.length) {
      final val = args[++i].toLowerCase();
      if (val == 'stable' || val == 'beta') channel = val;
    } else if (arg.startsWith('--channel=')) {
      final val = arg.substring('--channel='.length).toLowerCase();
      if (val == 'stable' || val == 'beta') channel = val;
    } else if (arg == '--app-id' && i + 1 < args.length) {
      appId = args[++i];
    } else if (arg.startsWith('--app-id=')) {
      appId = arg.substring('--app-id='.length);
    } else if (arg == '--title' && i + 1 < args.length) {
      title = args[++i];
    } else if (arg.startsWith('--title=')) {
      title = arg.substring('--title='.length);
    } else if (arg == '--width' && i + 1 < args.length) {
      width = int.tryParse(args[++i]) ?? width;
    } else if (arg.startsWith('--width=')) {
      width = int.tryParse(arg.substring('--width='.length)) ?? width;
    } else if (arg == '--height' && i + 1 < args.length) {
      height = int.tryParse(args[++i]) ?? height;
    } else if (arg.startsWith('--height=')) {
      height = int.tryParse(arg.substring('--height='.length)) ?? height;
    }
  }

  return _SetupOptions(
    showHelp: showHelp,
    dryRun: dryRun,
    counter: counter,
    backup: backup,
    flatpak: flatpak,
    snap: snap,
    channel: channel,
    appId: appId,
    title: title,
    width: width,
    height: height,
  );
}

void _printUsage() {
  stdout.writeln('''
Libadwaitter Linux Setup Generator

Usage:
  dart run libadwaitter:setup [options]

Native Linux / Wayland options:
  --title <name>         Initial GTK window title (defaults to pubspec.yaml name)
  --app-id <reverse.dns> Freedesktop/Wayland application ID (e.g. io.github.user.myapp)
  --width <px>           Initial window width (default: 900)
  --height <px>          Initial window height (default: 625)
  --counter              Also generate a starter Libadwaitter counter app in lib/main.dart

Distribution options (optional, does not affect native development):
  --flatpak              Generate Flatpak manifest, .desktop, .metainfo.xml, and bundle script
  --snap                 Generate snap/snapcraft.yaml with strict confinement and GNOME extension
  --all-packaging        Generate both Flatpak and Snap packaging
  --channel <type>       Release channel: stable (default) or beta

Other:
  --no-backup            Do not create .bak files before overwriting
  --dry-run              Preview changes without writing files
  -h, --help             Show this help message
''');
}

String _parseYamlScalarValue(String rawValue) {
  var value = rawValue.trim();
  if (value.isEmpty) return '';
  if ((value.startsWith('"') && value.length >= 2) ||
      (value.startsWith("'") && value.length >= 2)) {
    final quote = value[0];
    final endIdx = value.indexOf(quote, 1);
    if (endIdx > 0) {
      return value.substring(1, endIdx).trim();
    }
  }
  final commentIdx = value.indexOf('#');
  if (commentIdx >= 0) {
    value = value.substring(0, commentIdx).trim();
  }
  return value;
}

String _inferSlugFromPubspec(File pubspecFile) {
  final lines = pubspecFile.readAsLinesSync();
  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.startsWith('name:')) {
      final raw = _parseYamlScalarValue(trimmed.substring('name:'.length));
      if (raw.isNotEmpty) return raw;
    }
  }
  return 'libadwaitter_app';
}

String _inferAppId(Directory cwd, String slug) {
  final cmakeFile = File('${cwd.path}/linux/CMakeLists.txt');
  if (cmakeFile.existsSync()) {
    final match = RegExp(r'set\(APPLICATION_ID\s+"([^"]+)"\)')
        .firstMatch(cmakeFile.readAsStringSync());
    if (match != null && match.group(1) != null && match.group(1)!.isNotEmpty) {
      return match.group(1)!;
    }
  }
  return 'org.example.$slug';
}

void _updateCmakeApplicationId(Directory cwd, String appId) {
  final cmakeFile = File('${cwd.path}/linux/CMakeLists.txt');
  if (!cmakeFile.existsSync()) return;
  final content = cmakeFile.readAsStringSync();
  final updated = content.replaceAllMapped(
    RegExp(r'set\(APPLICATION_ID\s+"[^"]+"\)'),
    (_) => 'set(APPLICATION_ID "$appId")',
  );
  if (updated != content) {
    cmakeFile.writeAsStringSync(updated);
    stdout.writeln('Updated APPLICATION_ID in linux/CMakeLists.txt -> $appId');
  }
}

void _ensureCmakeX8664Baseline(Directory cwd) {
  final cmakeFile = File('${cwd.path}/linux/CMakeLists.txt');
  if (!cmakeFile.existsSync()) return;
  final content = cmakeFile.readAsStringSync();
  if (content.contains('-march=x86-64')) return;
  final pattern = RegExp(
    r'(function\(APPLY_STANDARD_SETTINGS\s+TARGET\)[\s\S]*?)(\nendfunction\(\))',
  );
  final updated = content.replaceFirstMapped(
    pattern,
    (m) => '${m.group(1)}\n'
        '  if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64)\$")\n'
        '    target_compile_options(\${TARGET} PRIVATE -march=x86-64 -mtune=generic)\n'
        '  endif()${m.group(2)}',
  );
  if (updated != content) {
    cmakeFile.writeAsStringSync(updated);
    stdout.writeln(
      'Configured x86-64 baseline (-march=x86-64 -mtune=generic) in linux/CMakeLists.txt',
    );
  }
}

void _writeFlatpakPackaging({
  required Directory cwd,
  required String appId,
  required String binaryName,
  required String title,
  required String channel,
}) {
  final dir = Directory('${cwd.path}/linux/packaging/flatpak');
  dir.createSync(recursive: true);

  final safeDesktopTitle = _sanitizeDesktopValue(title);
  final safeDesktopExec = _sanitizeDesktopValue(binaryName);
  final safeXmlTitle = _escapeXml(title);
  final safeXmlAppId = _escapeXml(appId);

  final desktopFile = File('${dir.path}/$appId.desktop');
  desktopFile.writeAsStringSync('''[Desktop Entry]
Type=Application
Name=$safeDesktopTitle
Exec=$safeDesktopExec
Icon=$appId
Terminal=false
Categories=Utility;GTK;
StartupNotify=true
StartupWMClass=$appId
''');

  final metainfoFile = File('${dir.path}/$appId.metainfo.xml');
  metainfoFile.writeAsStringSync('''<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>$safeXmlAppId</id>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>MIT</project_license>
  <name>$safeXmlTitle</name>
  <summary>$safeXmlTitle built with Libadwaitter</summary>
  <description>
    <p>$safeXmlTitle is a desktop application built with Flutter and Libadwaitter.</p>
  </description>
  <launchable type="desktop-id">$safeXmlAppId.desktop</launchable>
  <releases>
    <release version="0.1.0" date="2026-01-01" type="${channel == 'beta' ? 'development' : 'stable'}"/>
  </releases>
</component>
''');

  final svgFile = File('${dir.path}/$appId.svg');
  svgFile.writeAsStringSync(
      '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <rect x="12" y="12" width="104" height="104" rx="24" fill="#3584e4"/>
  <rect x="34" y="34" width="60" height="60" rx="14" fill="none" stroke="#ffffff" stroke-width="8"/>
  <circle cx="64" cy="64" r="10" fill="#ffffff"/>
</svg>
''');

  final manifestFile = File('${dir.path}/$appId.yml');
  manifestFile.writeAsStringSync('''app-id: $appId
runtime: org.gnome.Platform
runtime-version: '47'
sdk: org.freedesktop.Sdk
command: $binaryName
branch: $channel
finish-args:
  - --socket=wayland
  - --socket=fallback-x11
  - --share=ipc
  - --device=dri
modules:
  - name: $binaryName
    buildsystem: simple
    build-commands:
      - mkdir -p /app/bin /app/lib /app/data
      - cp -r bundle/* /app/
      - ln -sf /app/$binaryName /app/bin/$binaryName
      - install -Dm644 $appId.desktop /app/share/applications/$appId.desktop
      - install -Dm644 $appId.metainfo.xml /app/share/metainfo/$appId.metainfo.xml
      - install -Dm644 $appId.svg /app/share/icons/hicolor/scalable/apps/$appId.svg
    sources:
      - type: dir
        path: ../../../build/linux/x64/release/bundle
        dest: bundle
      - type: file
        path: $appId.desktop
      - type: file
        path: $appId.metainfo.xml
      - type: file
        path: $appId.svg
''');

  final scriptFile = File('${dir.path}/build-flatpak.sh');
  scriptFile.writeAsStringSync('''#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")/../../.." && pwd)"
PACKAGING_DIR="\$ROOT_DIR/linux/packaging/flatpak"
BUILD_DIR="\$ROOT_DIR/build/flatpak-build"
REPO_DIR="\$ROOT_DIR/build/flatpak-repo"
BUNDLE_OUT="\$ROOT_DIR/build/$appId-$channel.flatpak"

cd "\$ROOT_DIR"
flutter build linux --release

flatpak-builder --force-clean --repo="\$REPO_DIR" "\$BUILD_DIR" "\$PACKAGING_DIR/$appId.yml"
flatpak build-bundle "\$REPO_DIR" "\$BUNDLE_OUT" $appId $channel

echo "Flatpak bundle built: \$BUNDLE_OUT"
''');
  if (!Platform.isWindows) {
    Process.runSync('chmod', ['+x', scriptFile.path]);
  }
  stdout.writeln(
    'Generated Flatpak packaging ($channel) in linux/packaging/flatpak/',
  );
}

void _writeSnapPackaging({
  required Directory cwd,
  required String snapName,
  required String binaryName,
  required String title,
  required String channel,
}) {
  final snapDir = Directory('${cwd.path}/snap');
  snapDir.createSync(recursive: true);

  final safeYamlTitle = _escapeYamlSingleQuoted(title);
  final safeBlockTitle = title.replaceAll('\r', ' ').replaceAll('\n', ' ');

  final snapFile = File('${snapDir.path}/snapcraft.yaml');
  snapFile.writeAsStringSync('''name: $snapName
version: '0.1.0'
summary: $safeYamlTitle
description: |
  $safeBlockTitle built with Flutter and Libadwaitter.
base: core24
confinement: strict
grade: ${channel == 'beta' ? 'devel' : 'stable'}

apps:
  $snapName:
    command: $binaryName
    extensions: [gnome]
    plugs:
      - wayland
      - x11
      - opengl
      - desktop
      - desktop-legacy
      - gsettings
      - network

parts:
  $snapName:
    plugin: flutter
    source: .
    flutter-target: lib/main.dart
''');
  stdout.writeln('Generated Snap packaging ($channel) in snap/snapcraft.yaml');
}

String _inferTitleFromPubspec(File pubspecFile) {
  final lines = pubspecFile.readAsLinesSync();
  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.startsWith('name:')) {
      final raw = _parseYamlScalarValue(trimmed.substring('name:'.length));
      if (raw.isEmpty) break;
      return raw
          .split('_')
          .where((part) => part.isNotEmpty)
          .map((part) => part[0].toUpperCase() + part.substring(1))
          .join(' ');
    }
  }
  return 'Libadwaitter App';
}

String _escapeCString(String input) {
  return input
      .replaceAll('\\', '\\\\')
      .replaceAll('"', '\\"')
      .replaceAll('\r', '\\r')
      .replaceAll('\n', '\\n');
}

String _escapeDartSingleQuote(String input) {
  return input
      .replaceAll('\\', '\\\\')
      .replaceAll("'", "\\'")
      .replaceAll(r'$', r'\$')
      .replaceAll('\r', r'\r')
      .replaceAll('\n', r'\n');
}

String _escapeXml(String input) {
  return input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

String _sanitizeDesktopValue(String input) {
  return input
      .replaceAll('\\', '\\\\')
      .replaceAll('\r', ' ')
      .replaceAll('\n', ' ');
}

String _escapeYamlSingleQuoted(String input) {
  final singleLine = input.replaceAll('\r', ' ').replaceAll('\n', ' ');
  return "'${singleLine.replaceAll("'", "''")}'";
}

String _renderMyApplicationCc({
  required String title,
  required String binaryName,
  required int width,
  required int height,
}) {
  final escapedTitle = _escapeCString(title);
  final escapedBinaryName = _escapeCString(binaryName);
  return _myApplicationCcTemplate
      .replaceAll('__APP_TITLE__', escapedTitle)
      .replaceAll('__BINARY_NAME__', escapedBinaryName)
      .replaceAll('__WINDOW_WIDTH__', width.toString())
      .replaceAll('__WINDOW_HEIGHT__', height.toString());
}

String _renderCounterMainDart({required String title}) {
  final escapedTitle = _escapeDartSingleQuote(title);
  return '''import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

void main() {
  runApp(const CounterApp());
}

class CounterApp extends StatelessWidget {
  const CounterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const AdwApplication(
      title: '$escapedTitle',
      home: AdwWindow(
        child: CounterHomePage(),
      ),
    );
  }
}

class CounterHomePage extends StatefulWidget {
  const CounterHomePage({super.key});

  @override
  State<CounterHomePage> createState() => _CounterHomePageState();
}

class _CounterHomePageState extends State<CounterHomePage> {
  int _counter = 0;

  @override
  Widget build(BuildContext context) {
    return AdwToolbarView(
      bottomSafeArea: false,
      topBar: const AdwHeaderBar(
        showWindowControls: true,
        title: Text('$escapedTitle'),
      ),
      content: AdwPreferencesPage(
        title: const Text('Counter Demo'),
        description: const Text(
          'Flutter Linux application configured with Libadwaitter.',
        ),
        children: [
          AdwPreferencesGroup(
            children: [
              AdwActionRow(
                title: const Text('Button Taps'),
                subtitle: const Text('You have pushed the button this many times'),
                suffix: Text(
                  '\$_counter',
                  style: AdwTheme.of(context).typography.title2,
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AdwButton(
                onPressed: _counter > 0
                    ? () => setState(() => _counter = 0)
                    : null,
                child: const Text('Reset'),
              ),
              const SizedBox(width: 12),
              AdwButton.suggested(
                isPill: true,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                onPressed: () => setState(() => _counter++),
                child: const Text('+ Increment'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
''';
}

const String _myApplicationCcTemplate = r'''#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

struct WindowDrawState {
  GtkWidget* view;
  GtkWidget* root_overlay;
  gint last_width;
  gint last_height;
  gint full_draws_remaining;
  cairo_surface_t* corner_shadow_atlas;
  gint corner_shadow_scale;
  gboolean corner_shadow_active;
};

static void destroy_window_draw_state(gpointer data) {
  auto* state = static_cast<WindowDrawState*>(data);
  if (state != nullptr) {
    if (state->corner_shadow_atlas != nullptr) {
      cairo_surface_destroy(state->corner_shadow_atlas);
      state->corner_shadow_atlas = nullptr;
    }
    g_free(state);
  }
}

static void draw_corner_shadows(GtkWidget* widget, cairo_t* cr,
                                WindowDrawState* state);

static void invalidate_window_decoration(WindowDrawState* state) {
  if (state != nullptr) {
    state->full_draws_remaining = 3;
  }
}

static gboolean on_window_state_event(GtkWidget* widget,
                                      GdkEventWindowState* event,
                                      gpointer user_data) {
  invalidate_window_decoration(static_cast<WindowDrawState*>(user_data));
  return FALSE;
}

static void on_window_active_changed(GObject* object, GParamSpec* pspec,
                                     gpointer user_data) {
  invalidate_window_decoration(static_cast<WindowDrawState*>(user_data));
}

static void on_window_style_updated(GtkWidget* widget, gpointer user_data) {
  invalidate_window_decoration(static_cast<WindowDrawState*>(user_data));
}

static void on_window_size_allocate(GtkWidget* widget,
                                    GtkAllocation* allocation,
                                    gpointer user_data) {
  auto* state = static_cast<WindowDrawState*>(user_data);
  if (state != nullptr && (allocation->width != state->last_width ||
                           allocation->height != state->last_height)) {
    state->last_width = allocation->width;
    state->last_height = allocation->height;
    state->full_draws_remaining = 3;
  }
}

static gboolean window_draw_cb(GtkWidget* widget, cairo_t* cr,
                               gpointer user_data) {
  auto* state = static_cast<WindowDrawState*>(user_data);

  // Fast path for 60 FPS Flutter frame commits: when the dirty region lies
  // strictly inside FlView's bounds and the CSD decoration shadow has already
  // been rendered, skip re-clearing the Cairo backing store and skip GTK3's
  // per-frame CPU Gaussian blur of `decoration { box-shadow }`.
  if (state != nullptr && state->full_draws_remaining <= 0 &&
      state->view != nullptr && gtk_widget_get_mapped(state->view)) {
    gboolean has_extra_overlays = FALSE;
    if (state->root_overlay != nullptr) {
      GList* children =
          gtk_container_get_children(GTK_CONTAINER(state->root_overlay));
      has_extra_overlays = (children != nullptr && children->next != nullptr);
      g_list_free(children);
    }
    if (!has_extra_overlays) {
      gint vx = 0, vy = 0;
      if (gtk_widget_translate_coordinates(state->view, widget, 0, 0, &vx,
                                           &vy)) {
        GtkAllocation view_alloc;
        gtk_widget_get_allocation(state->view, &view_alloc);
        double x1 = 0, y1 = 0, x2 = 0, y2 = 0;
        cairo_clip_extents(cr, &x1, &y1, &x2, &y2);
        if (x1 >= vx && y1 >= vy && x2 <= vx + view_alloc.width &&
            y2 <= vy + view_alloc.height) {
          GtkWidget* child = gtk_bin_get_child(GTK_BIN(widget));
          if (child != nullptr) {
            gtk_container_propagate_draw(GTK_CONTAINER(widget), child, cr);
          }
          draw_corner_shadows(widget, cr, state);
          return TRUE;
        }
      }
    }
  }

  if (state != nullptr && state->full_draws_remaining > 0) {
    state->full_draws_remaining--;
  }

  cairo_save(cr);
  cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
  cairo_paint(cr);
  cairo_restore(cr);
  return FALSE;
}

static gboolean is_window_square_corners(GtkWidget* toplevel) {
  if (toplevel == nullptr) {
    return FALSE;
  }
  GdkWindow* gdk_win = gtk_widget_get_window(toplevel);
  if (gdk_win == nullptr) {
    return FALSE;
  }
  GdkWindowState state = gdk_window_get_state(gdk_win);
  return (state & (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN |
                   GDK_WINDOW_STATE_TILED | GDK_WINDOW_STATE_TOP_TILED |
                   GDK_WINDOW_STATE_RIGHT_TILED | GDK_WINDOW_STATE_BOTTOM_TILED |
                   GDK_WINDOW_STATE_LEFT_TILED)) != 0;
}

static void ensure_corner_shadow_atlas(WindowDrawState* state,
                                       GtkWidget* window) {
  gint scale = gtk_widget_get_scale_factor(window);
  if (scale < 1) {
    scale = 1;
  }
  gboolean active = gtk_window_is_active(GTK_WINDOW(window));
  if (state->corner_shadow_atlas != nullptr &&
      state->corner_shadow_scale == scale &&
      state->corner_shadow_active == active) {
    return;
  }
  if (state->corner_shadow_atlas != nullptr) {
    cairo_surface_destroy(state->corner_shadow_atlas);
    state->corner_shadow_atlas = nullptr;
  }
  const gint atlas_size = 96;
  cairo_surface_t* surface = cairo_image_surface_create(
      CAIRO_FORMAT_ARGB32, atlas_size * scale, atlas_size * scale);
  cairo_surface_set_device_scale(surface, scale, scale);
  cairo_t* cr = cairo_create(surface);
  cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
  cairo_paint(cr);
  cairo_set_operator(cr, CAIRO_OPERATOR_OVER);

  GtkStyleContext* ctx = gtk_style_context_new();
  GtkWidgetPath* path = gtk_widget_path_new();
  gtk_widget_path_append_type(path, GTK_TYPE_WIDGET);
  gtk_style_context_set_path(ctx, path);
  gtk_widget_path_unref(path);

  GtkCssProvider* provider = gtk_css_provider_new();
  const gchar* css =
      active
          ? "* { border-radius: 15px; background-color: transparent; "
            "border: none; box-shadow: 0 1px 4px 0 rgba(0, 0, 0, 0.34); }"
          : "* { border-radius: 15px; background-color: transparent; "
            "border: none; box-shadow: 0 1px 4px 0 rgba(0, 0, 0, 0.18); }";
  gtk_css_provider_load_from_data(provider, css, -1, nullptr);
  gtk_style_context_add_provider(ctx, GTK_STYLE_PROVIDER(provider),
                                 GTK_STYLE_PROVIDER_PRIORITY_USER);
  gtk_render_background(ctx, cr, 16.0, 16.0, 64.0, 64.0);
  g_object_unref(provider);
  g_object_unref(ctx);
  cairo_destroy(cr);

  state->corner_shadow_atlas = surface;
  state->corner_shadow_scale = scale;
  state->corner_shadow_active = active;
}

static void draw_corner_shadows(GtkWidget* widget, cairo_t* cr,
                                WindowDrawState* state) {
  if (state == nullptr || state->view == nullptr ||
      !gtk_widget_get_mapped(state->view) ||
      is_window_square_corners(widget)) {
    return;
  }
  gint vx = 0, vy = 0;
  if (!gtk_widget_translate_coordinates(state->view, widget, 0, 0, &vx, &vy)) {
    return;
  }
  GtkAllocation view_alloc;
  gtk_widget_get_allocation(state->view, &view_alloc);
  const double r = 15.0;
  if (view_alloc.width <= r * 2.0 || view_alloc.height <= r * 2.0) {
    return;
  }
  ensure_corner_shadow_atlas(state, widget);
  if (state->corner_shadow_atlas == nullptr) {
    return;
  }

  double cx1 = 0, cy1 = 0, cx2 = 0, cy2 = 0;
  cairo_clip_extents(cr, &cx1, &cy1, &cx2, &cy2);

  const double vw = static_cast<double>(view_alloc.width);
  const double vh = static_cast<double>(view_alloc.height);
  const double vx_d = static_cast<double>(vx);
  const double vy_d = static_cast<double>(vy);

  struct CornerSpec {
    double wx;
    double wy;
    double sx;
    double sy;
    double arc_cx;
    double arc_cy;
    double a1;
    double a2;
  };
  const CornerSpec corners[4] = {
      {vx_d, vy_d, 16.0, 16.0, vx_d + r, vy_d + r, G_PI, -G_PI_2},
      {vx_d + vw - r, vy_d, 65.0, 16.0, vx_d + vw - r, vy_d + r, -G_PI_2, 0.0},
      {vx_d, vy_d + vh - r, 16.0, 65.0, vx_d + r, vy_d + vh - r, G_PI_2, G_PI},
      {vx_d + vw - r, vy_d + vh - r, 65.0, 65.0, vx_d + vw - r, vy_d + vh - r,
       0.0, G_PI_2},
  };

  for (int i = 0; i < 4; i++) {
    const CornerSpec& c = corners[i];
    if (cx2 <= c.wx || cx1 >= c.wx + r || cy2 <= c.wy || cy1 >= c.wy + r) {
      continue;
    }
    cairo_save(cr);
    cairo_new_path(cr);
    cairo_rectangle(cr, c.wx, c.wy, r, r);
    cairo_new_sub_path(cr);
    cairo_move_to(cr, c.arc_cx, c.arc_cy);
    cairo_arc(cr, c.arc_cx, c.arc_cy, r, c.a1, c.a2);
    cairo_close_path(cr);
    cairo_set_fill_rule(cr, CAIRO_FILL_RULE_EVEN_ODD);
    cairo_clip(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_SOURCE);
    cairo_set_source_surface(cr, state->corner_shadow_atlas, c.wx - c.sx,
                             c.wy - c.sy);
    cairo_paint(cr);
    cairo_restore(cr);
  }
}

static gboolean on_window_draw_after(GtkWidget* widget, cairo_t* cr,
                                     gpointer user_data) {
  draw_corner_shadows(widget, cr, static_cast<WindowDrawState*>(user_data));
  return FALSE;
}

static void first_frame_cb(MyApplication* self, FlView* view) {
  GtkWidget* toplevel = gtk_widget_get_toplevel(GTK_WIDGET(view));
  gtk_widget_show(toplevel);
}

static void configure_window_icon(GtkWindow* window) {
  g_autofree gchar* exe_path = g_file_read_link("/proc/self/exe", nullptr);
  if (exe_path != nullptr) {
    g_autofree gchar* exe_dir = g_path_get_dirname(exe_path);
    const gchar* candidates[] = {
        "__BINARY_NAME__.png",
        APPLICATION_ID ".png",
    };
    for (const gchar* filename : candidates) {
      g_autofree gchar* icon_path =
          g_build_filename(exe_dir, "data", filename, nullptr);
      if (g_file_test(icon_path, G_FILE_TEST_EXISTS)) {
        gtk_window_set_icon_from_file(window, icon_path, nullptr);
        gtk_window_set_default_icon_from_file(icon_path, nullptr);
        g_object_set_data_full(G_OBJECT(window), "libadwaitter-app-icon-path",
                               g_strdup(icon_path), g_free);
        return;
      }
    }
  }
  GtkIconTheme* theme = gtk_icon_theme_get_default();
  if (theme != nullptr && gtk_icon_theme_has_icon(theme, APPLICATION_ID)) {
    gtk_window_set_icon_name(window, APPLICATION_ID);
    gtk_window_set_default_icon_name(APPLICATION_ID);
  }
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  g_setenv("GTK_USE_PORTAL", "1", FALSE);
  g_setenv("GTK_CSD", "1", FALSE);
  MyApplication* self = MY_APPLICATION(application);

  g_set_prgname(APPLICATION_ID);
  g_set_application_name("__APP_TITLE__");

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, __WINDOW_WIDTH__, __WINDOW_HEIGHT__);

  GdkGeometry min_geometry = {};
  min_geometry.min_width = 360;
  min_geometry.min_height = 294;
  gtk_window_set_geometry_hints(window, nullptr, &min_geometry,
                                GDK_HINT_MIN_SIZE);

  // Configure RGBA visual for alpha transparency and rounded corners.
  GdkScreen* screen = gtk_window_get_screen(window);
  GdkVisual* visual = gdk_screen_get_rgba_visual(screen);
  if (visual != nullptr && gdk_screen_is_composited(screen)) {
    gtk_widget_set_app_paintable(GTK_WIDGET(window), TRUE);
    gtk_widget_set_visual(GTK_WIDGET(window), visual);
  }

  // Track CSD decoration draw state so 60 FPS Flutter frame commits don't
  // re-run Cairo clearing + CPU box-shadow Gaussian blur on every frame.
  auto* draw_state = g_new0(WindowDrawState, 1);
  draw_state->full_draws_remaining = 3;
  g_object_set_data_full(G_OBJECT(window), "libadwaitter-draw-state",
                         draw_state, destroy_window_draw_state);
  g_signal_connect(window, "draw", G_CALLBACK(window_draw_cb), draw_state);
  g_signal_connect_after(window, "draw", G_CALLBACK(on_window_draw_after),
                         draw_state);
  g_signal_connect(window, "size-allocate", G_CALLBACK(on_window_size_allocate),
                   draw_state);
  g_signal_connect(window, "window-state-event",
                   G_CALLBACK(on_window_state_event), draw_state);
  g_signal_connect(window, "notify::is-active",
                   G_CALLBACK(on_window_active_changed), draw_state);
  g_signal_connect(window, "style-updated", G_CALLBACK(on_window_style_updated),
                   draw_state);

  GtkStyleContext* win_ctx = gtk_widget_get_style_context(GTK_WIDGET(window));
  gtk_style_context_add_class(win_ctx, "libadwaitter-csd");

  GtkCssProvider* css_provider = gtk_css_provider_new();
  gtk_css_provider_load_from_data(
      css_provider,
      "window.libadwaitter-csd,"
      "window.libadwaitter-csd.background,"
      "window.libadwaitter-csd.background:backdrop,"
      "window.libadwaitter-csd.csd,"
      "window.libadwaitter-csd.csd:backdrop {"
      "  background-color: transparent;"
      "  background-image: none;"
      "  background: none;"
      "  border: none;"
      "  outline: none;"
      "  box-shadow: none;"
      "  border-radius: 15px;"
      "}"
      "window.libadwaitter-csd .libadwaitter-empty-titlebar,"
      "window.libadwaitter-csd .titlebar.libadwaitter-empty-titlebar,"
      "window.libadwaitter-csd .titlebar.libadwaitter-empty-titlebar:backdrop {"
      "  min-height: 0;"
      "  min-width: 0;"
      "  padding: 0;"
      "  margin: 0;"
      "  border: none;"
      "  background: none;"
      "  background-color: transparent;"
      "  background-image: none;"
      "  box-shadow: none;"
      "}"
      "window.libadwaitter-csd decoration,"
      "window.libadwaitter-csd.csd decoration {"
      "  border-radius: 15px;"
      "  background-color: transparent;"
      "  border: none;"
      "  outline: none;"
      "  box-shadow: 0 1px 4px 0 rgba(0, 0, 0, 0.34);"
      "  margin: 10px;"
      "}"
      "window.libadwaitter-csd:backdrop decoration,"
      "window.libadwaitter-csd.csd:backdrop decoration,"
      "window.libadwaitter-csd decoration:backdrop,"
      "window.libadwaitter-csd.csd decoration:backdrop {"
      "  box-shadow: 0 1px 4px 0 rgba(0, 0, 0, 0.18);"
      "}"
      "window.libadwaitter-csd.maximized,"
      "window.libadwaitter-csd.tiled,"
      "window.libadwaitter-csd.fullscreen {"
      "  border-radius: 0;"
      "}"
      "window.libadwaitter-csd.maximized decoration,"
      "window.libadwaitter-csd.tiled decoration,"
      "window.libadwaitter-csd.fullscreen decoration,"
      "window.libadwaitter-csd.csd.maximized decoration,"
      "window.libadwaitter-csd.csd.tiled decoration,"
      "window.libadwaitter-csd.csd.fullscreen decoration {"
      "  border-radius: 0;"
      "  box-shadow: none;"
      "  margin: 0;"
      "}",
      -1, nullptr);
  gtk_style_context_add_provider_for_screen(screen,
                                            GTK_STYLE_PROVIDER(css_provider),
                                            GTK_STYLE_PROVIDER_PRIORITY_USER);
  g_object_unref(css_provider);

  // Enable native GTK3 CSD with a 0px titlebar so Flutter draws AdwHeaderBar
  // while GTK3 manages native shadow extents and Wayland/KWin CSD negotiation.
  GtkWidget* empty_titlebar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
  gtk_widget_set_size_request(empty_titlebar, 0, 0);
  gtk_style_context_add_class(
      gtk_widget_get_style_context(empty_titlebar),
      "libadwaitter-empty-titlebar");
  gtk_window_set_titlebar(window, empty_titlebar);
  gtk_window_set_decorated(window, TRUE);
  gtk_window_set_title(window, "__APP_TITLE__");
  configure_window_icon(window);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color = {0.0, 0.0, 0.0, 0.0};
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  GtkWidget* root_overlay = gtk_overlay_new();
  gtk_container_add(GTK_CONTAINER(root_overlay), GTK_WIDGET(view));
  gtk_widget_show(root_overlay);
  gtk_container_add(GTK_CONTAINER(window), root_overlay);
  g_object_set_data(G_OBJECT(window), "libadwaitter-root-overlay",
                    root_overlay);
  draw_state->view = GTK_WIDGET(view);
  draw_state->root_overlay = root_overlay;

  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  // Registers LibadwaitterPlugin and all native Linux bridges automatically.
  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;
  return TRUE;
}

static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

static void my_application_shutdown(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_init(MyApplication* self) {}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

MyApplication* my_application_new() {
  g_set_prgname(APPLICATION_ID);
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
''';
