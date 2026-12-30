import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Source of a discovered system file context-menu action.
enum AdwFileSystemActionSource {
  /// Executable script from `$XDG_DATA_HOME/nautilus/scripts` (GNOME).
  nautilusScript,

  /// Declarative `.desktop` action from KDE KIO Service Menus
  /// (`kio/servicemenus`, `kservices5/ServiceMenus`, or `kservices6/ServiceMenus`).
  kdeServiceMenu,

  /// Declarative `.desktop` action from `filemanager-actions` / `nautilus-actions`.
  fileManagerAction,

  /// Action provided by a `nautilus-python` extension executed in an isolated
  /// Python host process.
  nautilusExtension,

  /// Generic OS-provided action.
  system,
}

/// An installed desktop application capable of opening one or more files.
@immutable
class AdwOpenWithApp {
  final String id;
  final String name;
  final String description;
  final String? iconName;
  final bool isDefault;

  const AdwOpenWithApp({
    required this.id,
    required this.name,
    this.description = '',
    this.iconName,
    this.isDefault = false,
  });

  factory AdwOpenWithApp.fromMap(Map<dynamic, dynamic> map) {
    return AdwOpenWithApp(
      id: (map['id'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      iconName: map['iconName'] as String?,
      isDefault: (map['isDefault'] as bool?) ?? false,
    );
  }
}

/// A discovered desktop file action (e.g. Nautilus script or KDE Service Menu).
@immutable
class AdwFileSystemAction {
  final String id;
  final String label;
  final AdwFileSystemActionSource source;

  /// Optional submenu or folder grouping name (empty string for top-level).
  final String group;

  /// Executable path (for scripts) or `.desktop` `Exec` command template.
  final String command;

  /// Optional themed icon name reported by the system.
  final String? iconName;

  const AdwFileSystemAction({
    required this.id,
    required this.label,
    required this.source,
    this.group = '',
    required this.command,
    this.iconName,
  });

  factory AdwFileSystemAction.fromMap(Map<dynamic, dynamic> map) {
    final sourceStr = map['source'] as String?;
    final source = switch (sourceStr) {
      'nautilusScript' => AdwFileSystemActionSource.nautilusScript,
      'kdeServiceMenu' => AdwFileSystemActionSource.kdeServiceMenu,
      'fileManagerAction' => AdwFileSystemActionSource.fileManagerAction,
      'nautilusExtension' => AdwFileSystemActionSource.nautilusExtension,
      _ => AdwFileSystemActionSource.system,
    };
    return AdwFileSystemAction(
      id: (map['id'] as String?) ?? '',
      label: (map['label'] as String?) ?? '',
      source: source,
      group: (map['group'] as String?) ?? '',
      command: (map['command'] as String?) ?? '',
      iconName: map['iconName'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'label': label,
        'source': source.name,
        'group': group,
        'command': command,
        if (iconName != null) 'iconName': iconName,
      };
}

/// Cross-platform bridge for native desktop file actions and "Open With…" apps.
///
/// Currently implemented on Linux (GNOME `GAppInfo` / Nautilus scripts and KDE
/// KIO Service Menus, plus `org.freedesktop.FileManager1` and terminal launch)
/// and Windows (`SHAssocEnumHandlers` / Registry shell verbs / `SendTo` /
/// Windows Terminal / `explorer.exe /select,`). Safely returns empty lists /
/// `false` on unsupported platforms (Android, iOS, macOS, Web).
class AdwFileActions {
  AdwFileActions._();

  static const MethodChannel _channel =
      MethodChannel('libadwaitter/file_actions');

  /// Whether native desktop file actions are supported on the current platform.
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows);

  /// Returns installed applications capable of opening [paths].
  static Future<List<AdwOpenWithApp>> getOpenWithApps(
    List<String> paths,
  ) async {
    if (!isSupported || paths.isEmpty) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'getOpenWithApps',
        {'paths': paths},
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(AdwOpenWithApp.fromMap)
          .where((app) => app.id.isNotEmpty)
          .toList(growable: false);
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// Launches [paths] with the application identified by [appId].
  static Future<bool> openWithApp(String appId, List<String> paths) async {
    if (!isSupported || appId.isEmpty || paths.isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'openWithApp',
        {'appId': appId, 'paths': paths},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Opens the operating system's native "Open With…" dialog for [paths]:
  /// * Windows 10/11: `SHOpenWithDialog` (supports Win32 EXEs and Store/MSIX
  ///   apps, plus "Always use this app").
  /// * Linux (GNOME/KDE): `GtkAppChooserDialog`.
  static Future<bool> showOpenWithDialog(List<String> paths) async {
    if (!isSupported || paths.isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'showOpenWithDialog',
        {'paths': paths},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Discovers system context-menu actions matching [paths].
  ///
  /// On Linux, this scans GNOME Nautilus scripts
  /// (`$XDG_DATA_HOME/nautilus/scripts`) and KDE KIO Service Menus
  /// (`kio/servicemenus` and `kservices5/ServiceMenus`).
  static Future<List<AdwFileSystemAction>> getSystemActions(
    List<String> paths, {
    bool isBackground = false,
  }) async {
    if (!isSupported) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'getSystemActions',
        {
          'paths': paths,
          'isBackground': isBackground,
        },
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(AdwFileSystemAction.fromMap)
          .where((action) => action.id.isNotEmpty && action.label.isNotEmpty)
          .toList(growable: false);
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// Executes a previously discovered [action] on [paths].
  static Future<bool> runSystemAction(
    AdwFileSystemAction action,
    List<String> paths, {
    String? currentDirectory,
  }) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'runSystemAction',
        {
          'id': action.id,
          'source': action.source.name,
          'command': action.command,
          'paths': paths,
          if (currentDirectory != null) 'currentDirectory': currentDirectory,
        },
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Returns whether [path] is a runnable executable file on the host OS:
  /// * Linux: regular file with execute permission (`+x`) matching an ELF
  ///   binary, shebang script, executable content type, or common executable
  ///   extension (`.AppImage`, `.sh`, `.run`, `.desktop`, etc.).
  /// * Windows: existing file with a runnable extension (`.exe`, `.bat`,
  ///   `.cmd`, `.msi`, `.ps1`, `.vbs`, etc.).
  ///
  /// Always returns `false` on unsupported platforms (Android, iOS, macOS, Web).
  static Future<bool> isExecutable(String path) async {
    if (!isSupported || path.isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'isExecutable',
        {'path': path},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Executes [path] directly, inside the system terminal emulator when
  /// [inTerminal] is `true`, and elevated (Polkit `pkexec` on Linux, UAC
  /// `runas` on Windows) when [asAdmin] is `true`.
  ///
  /// Always returns `false` on unsupported platforms (Android, iOS, macOS, Web).
  static Future<bool> runExecutable(
    String path, {
    bool inTerminal = false,
    bool asAdmin = false,
  }) async {
    if (!isSupported || path.isEmpty || path.contains('\u0000')) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'runExecutable',
        {
          'path': path,
          'inTerminal': inTerminal,
          'asAdmin': asAdmin,
        },
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Opens the user's terminal emulator at [directoryPath].
  static Future<bool> openInTerminal(String directoryPath) async {
    if (!isSupported || directoryPath.isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'openInTerminal',
        {'path': directoryPath},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Reveals [path] in the system file manager via
  /// `org.freedesktop.FileManager1.ShowItems` (with parent-URI fallback) on
  /// Linux, or `explorer.exe /select,` on Windows.
  static Future<bool> revealInFileManager(String path) async {
    if (!isSupported || path.isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'revealInFileManager',
        {'path': path},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Creates a native desktop shortcut for [targetPath]:
  /// * Windows: `.lnk` shell link via `IShellLinkW` / `IPersistFile`.
  /// * Linux: executable Freedesktop `.desktop` launcher.
  ///
  /// When [destinationDir] is omitted, the shortcut is placed next to
  /// [targetPath]. Returns the created shortcut path, or `null` on failure or
  /// unsupported platforms.
  static Future<String?> createShortcut(
    String targetPath, {
    String? destinationDir,
  }) async {
    if (!isSupported || targetPath.isEmpty) return null;
    try {
      return await _channel.invokeMethod<String>(
        'createShortcut',
        {
          'path': targetPath,
          if (destinationDir != null && destinationDir.isNotEmpty)
            'destinationDir': destinationDir,
        },
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
