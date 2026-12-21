import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Preference controlling whether [AdwSystemIcon] resolves icons from the host
/// operating system (`GtkIconTheme` on Linux, Shell/WIC on Windows) or always
/// renders the caller-provided fallback widget (e.g. `adwaitter_icons`).
enum AdwSystemIconMode {
  /// Uses native system icons on Linux and Windows, falling back cleanly when
  /// unavailable or on other platforms (Android, iOS, macOS, Web).
  auto,

  /// Attempts native system icon resolution first and falls back on miss.
  system,

  /// Always renders the fallback widget (e.g. `adwaitter_icons`) without
  /// querying the native platform channel.
  adwaitter,
}

class _CachedIconData {
  final Uint8List bytes;
  final bool isSymbolic;

  const _CachedIconData(this.bytes, {required this.isSymbolic});
}

/// Cross-platform bridge for native OS icons on Linux (`GtkIconTheme`) and
/// Windows (`IShellItemImageFactory` / `SHGetFileInfoW` / `SHGetStockIconInfo`).
///
/// Android, iOS, macOS, and Web safely return `null` without errors.
class AdwSystemIcons {
  AdwSystemIcons._();

  static const MethodChannel _channel = MethodChannel('libadwaitter/icons');
  static const int _maxCacheEntries = 256;

  static bool _handlerRegistered = false;
  static bool _themeLoaded = false;

  static final LinkedHashMap<String, _CachedIconData?> _cache =
      LinkedHashMap<String, _CachedIconData?>();
  static final Map<String, Future<_CachedIconData?>> _inFlight =
      <String, Future<_CachedIconData?>>{};

  /// Global icon resolution mode shared by [AdwSystemIcon] widgets.
  ///
  /// Defaults to [AdwSystemIconMode.adwaitter] (recommended) so apps use
  /// compile-time bundled Flutter icons with zero runtime IPC or first-frame
  /// flicker. Apps and users may opt into [AdwSystemIconMode.system] or
  /// [AdwSystemIconMode.auto] to load host OS icons on Linux and Windows.
  static final ValueNotifier<AdwSystemIconMode> modeNotifier =
      ValueNotifier<AdwSystemIconMode>(AdwSystemIconMode.adwaitter);

  /// Current host icon theme name (e.g. `breeze`, `Adwaita`, `windows-shell`).
  ///
  /// Automatically updated on Linux when the user changes their system icon
  /// theme, which also clears the in-memory icon cache.
  static final ValueNotifier<String?> themeNameNotifier =
      ValueNotifier<String?>(null);

  /// Whether native system icon resolution is supported on this platform.
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows);

  /// Active icon resolution mode.
  static AdwSystemIconMode get mode => modeNotifier.value;

  static set mode(AdwSystemIconMode value) {
    modeNotifier.value = value;
  }

  static bool _shouldQueryNative(AdwSystemIconMode? overrideMode) {
    final effective = overrideMode ?? modeNotifier.value;
    if (effective == AdwSystemIconMode.adwaitter) return false;
    return isSupported;
  }

  static void _ensureHandler() {
    if (!isSupported || _handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onIconThemeChanged') {
        final next = call.arguments as String?;
        final previous = themeNameNotifier.value;
        if (next != previous) {
          if (previous != null) {
            clearCache();
          }
          themeNameNotifier.value = next;
        }
      }
    });
  }

  /// Fetches the active host icon theme name, or `null` if unsupported.
  static Future<String?> getIconThemeName() async {
    if (!isSupported) return null;
    _ensureHandler();
    try {
      final name = await _channel.invokeMethod<String>('getIconThemeName');
      _themeLoaded = true;
      if (themeNameNotifier.value != name) {
        themeNameNotifier.value = name;
      }
      return name;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Clears all cached icon bytes and in-flight entries.
  static void clearCache() {
    _cache.clear();
  }

  static _CachedIconData? _cacheGet(String key) {
    final val = _cache.remove(key);
    if (val != null || _cache.containsKey(key)) {
      _cache[key] = val;
    }
    return val;
  }

  static void _cachePut(String key, _CachedIconData? value) {
    _cache.remove(key);
    _cache[key] = value;
    while (_cache.length > _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  static bool _cacheContains(String key) => _cache.containsKey(key);

  static _CachedIconData? _decodeResult(dynamic raw) {
    if (raw is Uint8List) {
      return raw.isNotEmpty
          ? _CachedIconData(raw, isSymbolic: false)
          : null;
    }
    if (raw is Map<dynamic, dynamic>) {
      final bytes = raw['bytes'];
      if (bytes is Uint8List && bytes.isNotEmpty) {
        return _CachedIconData(
          bytes,
          isSymbolic: (raw['isSymbolic'] as bool?) ?? false,
        );
      }
    }
    return null;
  }

  static String _namedCacheKey(
    String name,
    List<String> fallbacks,
    int size,
    int scale,
  ) {
    final safeSize = size.clamp(8, 512);
    final safeScale = scale.clamp(1, 4);
    final fbKey = fallbacks.isEmpty ? '' : fallbacks.join(',');
    return 'n:$name|$fbKey:$safeSize:$safeScale';
  }

  static String _fileCacheKey(
    String path,
    int size,
    int scale,
    bool? isDirectory,
  ) {
    final safeSize = size.clamp(8, 512);
    final safeScale = scale.clamp(1, 4);
    if (isDirectory == true) {
      return 'f:dir:$safeSize:$safeScale';
    }
    // Share cache entries for regular files with the same extension so a
    // folder with 100 PNGs performs only 1 native lookup.
    final lastSep = path.lastIndexOf('/');
    final lastBack = path.lastIndexOf('\\');
    final baseStart =
        (lastSep > lastBack ? lastSep : lastBack) + 1;
    final basename = baseStart > 0 ? path.substring(baseStart) : path;
    final dot = basename.lastIndexOf('.');
    if (isDirectory == false && dot > 0 && dot < basename.length - 1) {
      final ext = basename.substring(dot).toLowerCase();
      if (ext != '.desktop' && ext != '.lnk' && ext != '.exe') {
        return 'f:ext:$ext:$safeSize:$safeScale';
      }
    }
    final dirFlag = isDirectory == null ? 'a' : 'f';
    return 'f:$path:$safeSize:$safeScale:$dirFlag';
  }

  /// Synchronously returns cached PNG bytes for a named icon lookup, or `null`
  /// if not yet cached.
  static Uint8List? getCachedIcon(
    String name, {
    List<String> fallbacks = const [],
    int size = 16,
    int scale = 1,
  }) {
    final key = _namedCacheKey(name, fallbacks, size, scale);
    return _cacheContains(key) ? _cacheGet(key)?.bytes : null;
  }

  /// Synchronously returns cached PNG bytes for a file icon lookup, or `null`
  /// if not yet cached.
  static Uint8List? getCachedFileIcon(
    String path, {
    int size = 16,
    int scale = 1,
    bool? isDirectory,
  }) {
    final key = _fileCacheKey(path, size, scale, isDirectory);
    return _cacheContains(key) ? _cacheGet(key)?.bytes : null;
  }

  /// Resolves a named XDG/system icon (e.g. `kdeconnect`, `filelight`,
  /// `folder`, `document-save-symbolic`) to PNG bytes.
  static Future<Uint8List?> resolveIcon(
    String name, {
    List<String> fallbacks = const [],
    int size = 16,
    int scale = 1,
    Color? color,
    AdwSystemIconMode? mode,
  }) async {
    final data = await _resolveIconData(
      name,
      fallbacks: fallbacks,
      size: size,
      scale: scale,
      mode: mode,
    );
    return data?.bytes;
  }

  static Future<_CachedIconData?> _resolveIconData(
    String name, {
    List<String> fallbacks = const [],
    int size = 16,
    int scale = 1,
    AdwSystemIconMode? mode,
  }) async {
    if ((name.isEmpty && fallbacks.isEmpty) || !_shouldQueryNative(mode)) {
      return null;
    }
    _ensureHandler();
    if (!_themeLoaded) {
      _themeLoaded = true;
      // Warm theme name in the background without blocking icon lookup.
      getIconThemeName();
    }
    final safeSize = size.clamp(8, 512);
    final safeScale = scale.clamp(1, 4);
    final key = _namedCacheKey(name, fallbacks, safeSize, safeScale);
    if (_cacheContains(key)) return _cacheGet(key);
    final pending = _inFlight[key];
    if (pending != null) return pending;

    final future = () async {
      try {
        // Symbolic icons are always fetched in white and tinted on the GPU via
        // BlendMode.srcIn so light/dark/hover/focus changes require zero IPC.
        final args = <String, Object>{
          'name': name,
          if (fallbacks.isNotEmpty) 'fallbacks': fallbacks,
          'size': safeSize,
          'scale': safeScale,
          'color': 0xFFFFFFFF,
        };
        final raw = await _channel.invokeMethod<dynamic>('resolveIcon', args);
        final decoded = _decodeResult(raw);
        _cachePut(key, decoded);
        return decoded;
      } on PlatformException {
        _cachePut(key, null);
        return null;
      } on MissingPluginException {
        return null;
      } finally {
        _inFlight.remove(key);
      }
    }();
    _inFlight[key] = future;
    return future;
  }

  /// Resolves the native OS icon for a file path, URI, or extension (e.g.
  /// `report.pdf` or `/home/user/Documents`) to PNG bytes.
  static Future<Uint8List?> resolveFileIcon(
    String path, {
    int size = 16,
    int scale = 1,
    bool? isDirectory,
    AdwSystemIconMode? mode,
  }) async {
    final data = await _resolveFileIconData(
      path,
      size: size,
      scale: scale,
      isDirectory: isDirectory,
      mode: mode,
    );
    return data?.bytes;
  }

  static Future<_CachedIconData?> _resolveFileIconData(
    String path, {
    int size = 16,
    int scale = 1,
    bool? isDirectory,
    AdwSystemIconMode? mode,
  }) async {
    if (path.isEmpty || !_shouldQueryNative(mode)) return null;
    _ensureHandler();
    if (!_themeLoaded) {
      _themeLoaded = true;
      getIconThemeName();
    }
    final safeSize = size.clamp(8, 512);
    final safeScale = scale.clamp(1, 4);
    final key = _fileCacheKey(path, safeSize, safeScale, isDirectory);
    if (_cacheContains(key)) return _cacheGet(key);
    final pending = _inFlight[key];
    if (pending != null) return pending;

    final future = () async {
      try {
        final args = <String, Object>{
          'path': path,
          'size': safeSize,
          'scale': safeScale,
          if (isDirectory != null) 'isDirectory': isDirectory,
        };
        final raw = await _channel.invokeMethod<dynamic>(
          'resolveFileIcon',
          args,
        );
        final decoded = _decodeResult(raw);
        _cachePut(key, decoded);
        return decoded;
      } on PlatformException {
        _cachePut(key, null);
        return null;
      } on MissingPluginException {
        return null;
      } finally {
        _inFlight.remove(key);
      }
    }();
    _inFlight[key] = future;
    return future;
  }
}

/// Displays a native OS icon (on Linux and Windows) resolved via
/// [AdwSystemIcons], falling back seamlessly to [fallback] when disabled,
/// loading, missing, or running on another platform.
class AdwSystemIcon extends StatefulWidget {
  /// Named XDG/system icon (e.g. `kdeconnect`, `folder`, `edit-copy-symbolic`).
  final String? iconName;

  /// Optional ordered XDG/Freedesktop fallback icon names tried on Linux if
  /// [iconName] is absent from the active icon theme.
  final List<String> iconFallbacks;

  /// File path, URI, or extension used to look up the OS file-type icon.
  final String? filePath;

  /// Optional hint indicating whether [filePath] represents a directory.
  final bool? isDirectory;

  /// Logical pixel width and height.
  final double size;

  /// Optional foreground tint applied to `-symbolic` icons on Linux.
  final Color? color;

  /// Optional override for [AdwSystemIcons.modeNotifier].
  final AdwSystemIconMode? mode;

  /// Widget rendered when system icons are disabled, unsupported, loading, or
  /// not found in the active OS theme.
  final Widget? fallback;

  /// Resolves a named XDG/system icon.
  const AdwSystemIcon(
    String name, {
    super.key,
    this.iconFallbacks = const [],
    this.size = 16.0,
    this.color,
    this.mode,
    this.fallback,
  })  : iconName = name,
        filePath = null,
        isDirectory = null;

  /// Resolves the native OS icon for a file path, URI, or extension.
  const AdwSystemIcon.file(
    String path, {
    super.key,
    this.isDirectory,
    this.size = 16.0,
    this.mode,
    this.fallback,
  })  : iconName = null,
        iconFallbacks = const [],
        filePath = path,
        color = null;

  @override
  State<AdwSystemIcon> createState() => _AdwSystemIconState();
}

class _AdwSystemIconState extends State<AdwSystemIcon> {
  _CachedIconData? _data;
  bool _isLoading = false;
  String? _lastThemeName;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _lastThemeName = AdwSystemIcons.themeNameNotifier.value;
    AdwSystemIcons.modeNotifier.addListener(_handleModeChanged);
    AdwSystemIcons.themeNameNotifier.addListener(_handleThemeChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load(allowSetState: false);
  }

  @override
  void didUpdateWidget(covariant AdwSystemIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.iconName != widget.iconName ||
        !listEquals(oldWidget.iconFallbacks, widget.iconFallbacks) ||
        oldWidget.filePath != widget.filePath ||
        oldWidget.isDirectory != widget.isDirectory ||
        oldWidget.size != widget.size ||
        oldWidget.mode != widget.mode) {
      _load(allowSetState: true);
    }
  }

  @override
  void dispose() {
    AdwSystemIcons.modeNotifier.removeListener(_handleModeChanged);
    AdwSystemIcons.themeNameNotifier.removeListener(_handleThemeChanged);
    super.dispose();
  }

  void _handleModeChanged() {
    if (!mounted) return;
    _load(allowSetState: true);
  }

  void _handleThemeChanged() {
    if (!mounted) return;
    final next = AdwSystemIcons.themeNameNotifier.value;
    final previous = _lastThemeName;
    _lastThemeName = next;
    // Ignore the initial null -> themeName warm-up so icons don't re-query
    // and flicker on startup.
    if (previous == null || previous == next) return;
    _load(allowSetState: true);
  }

  void _load({required bool allowSetState}) {
    final requestId = ++_requestId;
    final effectiveMode = widget.mode ?? AdwSystemIcons.modeNotifier.value;
    if (effectiveMode == AdwSystemIconMode.adwaitter ||
        !AdwSystemIcons.isSupported) {
      if (_data != null || _isLoading) {
        if (allowSetState) {
          setState(() {
            _data = null;
            _isLoading = false;
          });
        } else {
          _data = null;
          _isLoading = false;
        }
      }
      return;
    }

    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final scale = dpr.ceil().clamp(1, 4);
    final intSize = widget.size.round().clamp(8, 512);

    // Check cache synchronously first so already-resolved icons paint on frame
    // 0 with zero flicker.
    final _CachedIconData? cached;
    final bool isCached;
    if (widget.filePath != null) {
      final key = AdwSystemIcons._fileCacheKey(
        widget.filePath!,
        intSize,
        scale,
        widget.isDirectory,
      );
      isCached = AdwSystemIcons._cacheContains(key);
      cached = isCached ? AdwSystemIcons._cacheGet(key) : null;
    } else if (widget.iconName != null) {
      final key = AdwSystemIcons._namedCacheKey(
        widget.iconName!,
        widget.iconFallbacks,
        intSize,
        scale,
      );
      isCached = AdwSystemIcons._cacheContains(key);
      cached = isCached ? AdwSystemIcons._cacheGet(key) : null;
    } else {
      isCached = true;
      cached = null;
    }

    if (isCached) {
      if (!identical(_data, cached) || _isLoading) {
        if (allowSetState) {
          setState(() {
            _data = cached;
            _isLoading = false;
          });
        } else {
          _data = cached;
          _isLoading = false;
        }
      }
      return;
    }

    // Wait for the native lookup without flashing the built-in fallback icon
    // theme (which causes a brief Adwaitter -> System jump).
    if (!_isLoading) {
      if (allowSetState) {
        setState(() => _isLoading = true);
      } else {
        _isLoading = true;
      }
    }

    final Future<_CachedIconData?> future;
    if (widget.filePath != null) {
      future = AdwSystemIcons._resolveFileIconData(
        widget.filePath!,
        size: intSize,
        scale: scale,
        isDirectory: widget.isDirectory,
        mode: effectiveMode,
      );
    } else if (widget.iconName != null) {
      future = AdwSystemIcons._resolveIconData(
        widget.iconName!,
        fallbacks: widget.iconFallbacks,
        size: intSize,
        scale: scale,
        mode: effectiveMode,
      );
    } else {
      if (_isLoading) {
        if (allowSetState) {
          setState(() => _isLoading = false);
        } else {
          _isLoading = false;
        }
      }
      return;
    }

    future.then((data) {
      if (!mounted || requestId != _requestId) return;
      if (!identical(data, _data) || _isLoading) {
        setState(() {
          _data = data;
          _isLoading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data != null) {
      final tint = data.isSymbolic
          ? (widget.color ??
              ((widget.iconName?.endsWith('-symbolic') ?? false)
                  ? IconTheme.of(context).color
                  : null))
          : null;
      return Image.memory(
        data.bytes,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.contain,
        color: tint,
        colorBlendMode: tint != null ? BlendMode.srcIn : null,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
      );
    }
    if (_isLoading) {
      return SizedBox(width: widget.size, height: widget.size);
    }
    return widget.fallback ?? SizedBox(width: widget.size, height: widget.size);
  }
}
