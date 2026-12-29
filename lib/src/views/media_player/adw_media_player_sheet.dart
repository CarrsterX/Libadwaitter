import 'dart:math' as math;

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_media_player_backend.dart';
import 'adw_media_player_bar.dart';
import 'adw_media_player_config.dart';
import 'adw_media_player_controller.dart';
import 'adw_media_player_scope.dart';
import 'adw_media_track.dart';
import 'adw_now_playing_view.dart';

/// Universal bottom-sheet media player composing [AdwBottomSheet],
/// [AdwMediaPlayerBar] (as the persistent bottom bar), and [AdwNowPlayingView]
/// (as the expandable sheet).
///
/// Swiping up or tapping the bottom bar expands the full [AdwNowPlayingView];
/// swiping down or pressing close collapses it back to [AdwMediaPlayerBar].
///
/// **Use cases:** Music, podcast, or audiobook apps that need a persistent
/// mini-player bar over their main content with a smooth expandable now-playing
/// sheet.
///
/// ```dart
/// AdwMediaPlayerSheet(
///   content: MyLibraryPage(),
/// )
/// ```
///
/// {@category Universal Views}
class AdwMediaPlayerSheet extends StatefulWidget {
  final Widget content;
  final AdwMediaPlayerController? controller;
  final AdwMediaPlayerConfig config;
  final AdwMediaPlayerBackend? backend;
  final List<AdwMediaTrack> initialTracks;
  final int initialIndex;
  final bool? open;
  final bool initialOpen;
  final ValueChanged<bool>? onOpenChanged;
  final double bottomBarHeight;
  final bool showDragHandle;
  final bool fullWidth;
  final double? maxWidth;
  final bool revealBottomBar;
  final bool showCloseButton;
  final Widget? bottomBar;
  final Widget? sheet;
  final Widget? headerBar;
  final Widget? queuePanel;
  final Widget? seekBar;
  final Widget? transportControls;
  final Widget? volumeButton;
  final Widget Function(BuildContext context, AdwMediaTrack? track)?
      artworkBuilder;
  final Widget Function(BuildContext context)? emptyStateBuilder;
  final List<Widget> extraHeaderStartActions;
  final List<Widget> extraHeaderEndActions;

  const AdwMediaPlayerSheet({
    super.key,
    required this.content,
    this.controller,
    this.config = const AdwMediaPlayerConfig(),
    this.backend,
    this.initialTracks = const [],
    this.initialIndex = 0,
    this.open,
    this.initialOpen = false,
    this.onOpenChanged,
    this.bottomBarHeight = 68.0,
    this.showDragHandle = true,
    this.fullWidth = true,
    this.maxWidth,
    this.revealBottomBar = true,
    this.showCloseButton = true,
    this.bottomBar,
    this.sheet,
    this.headerBar,
    this.queuePanel,
    this.seekBar,
    this.transportControls,
    this.volumeButton,
    this.artworkBuilder,
    this.emptyStateBuilder,
    this.extraHeaderStartActions = const [],
    this.extraHeaderEndActions = const [],
  });

  @override
  State<AdwMediaPlayerSheet> createState() => _AdwMediaPlayerSheetState();
}

class _AdwMediaPlayerSheetState extends State<AdwMediaPlayerSheet> {
  AdwMediaPlayerController? _ownedController;
  AdwMediaPlayerController? _listenedController;
  late AdwMediaPlayerConfig _sheetConfig;
  bool _showQueue = false;

  AdwMediaPlayerController get _effectiveController =>
      widget.controller ?? _ownedController!;

  AdwMediaPlayerConfig _computeSheetConfig() {
    final wantControls =
        widget.showCloseButton && widget.config.showWindowControls;
    if (wantControls == widget.config.showWindowControls) {
      return widget.config;
    }
    return widget.config.copyWith(showWindowControls: wantControls);
  }

  void _attachQueueListener(AdwMediaPlayerController controller) {
    if (identical(_listenedController, controller)) return;
    _listenedController?.removeListener(_onControllerChanged);
    _listenedController = controller;
    _showQueue = controller.showQueue;
    controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    final nextShowQueue = _listenedController?.showQueue ?? false;
    if (nextShowQueue != _showQueue && mounted) {
      setState(() => _showQueue = nextShowQueue);
    }
  }

  @override
  void initState() {
    super.initState();
    _sheetConfig = _computeSheetConfig();
    if (widget.controller == null) {
      _ownedController = AdwMediaPlayerController(
        backend: widget.backend,
        config: widget.config,
        initialTracks: widget.initialTracks,
        initialIndex: widget.initialIndex,
      );
    } else {
      widget.controller!.updateConfig(widget.config);
    }
    _attachQueueListener(_effectiveController);
  }

  @override
  void didUpdateWidget(covariant AdwMediaPlayerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config != widget.config ||
        oldWidget.showCloseButton != widget.showCloseButton) {
      _sheetConfig = _computeSheetConfig();
    }
    if (oldWidget.controller != widget.controller) {
      if (widget.controller != null && _ownedController != null) {
        _ownedController!.dispose();
        _ownedController = null;
      } else if (widget.controller == null && _ownedController == null) {
        _ownedController = AdwMediaPlayerController(
          backend: widget.backend,
          config: widget.config,
          initialTracks: widget.initialTracks,
          initialIndex: widget.initialIndex,
        );
      }
      _effectiveController.updateConfig(widget.config);
      _attachQueueListener(_effectiveController);
    } else if (oldWidget.config != widget.config) {
      _effectiveController.updateConfig(widget.config);
    }
  }

  @override
  void dispose() {
    _listenedController?.removeListener(_onControllerChanged);
    _listenedController = null;
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _effectiveController;
    final config = widget.config;

    return AdwMediaPlayerScope(
      controller: controller,
      config: config,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final effectiveSheetWidth =
              (!widget.fullWidth && widget.maxWidth != null)
                  ? math.min(constraints.maxWidth, widget.maxWidth!)
                  : constraints.maxWidth;
          final sidebarCoversHeader =
              !config.elevatedHeaderBar && config.elevatedQueuePanel;
          final insetEnd = (sidebarCoversHeader &&
                  _showQueue &&
                  effectiveSheetWidth >= config.queueCollapseBreakpoint)
              ? config.queuePanelWidth
              : 0.0;

          return AdwBottomSheet(
            open: widget.open,
            initialOpen: widget.initialOpen,
            onOpenChanged: widget.onOpenChanged,
            bottomBarHeight: widget.bottomBarHeight,
            showDragHandle: widget.showDragHandle,
            dragHandleInsets: EdgeInsetsDirectional.only(end: insetEnd),
            fullWidth: widget.fullWidth,
            maxWidth: widget.maxWidth,
            revealBottomBar: widget.revealBottomBar,
            content: widget.content,
            bottomBar: widget.bottomBar ??
                AdwMediaPlayerBar(
                  controller: controller,
                  config: config,
                  embeddedInBottomSheet: true,
                ),
            sheet: widget.sheet ??
                AdwNowPlayingView(
                  controller: controller,
                  config: _sheetConfig,
                  headerBar: widget.headerBar,
                  queuePanel: widget.queuePanel,
                  seekBar: widget.seekBar,
                  transportControls: widget.transportControls,
                  volumeButton: widget.volumeButton,
                  artworkBuilder: widget.artworkBuilder,
                  emptyStateBuilder: widget.emptyStateBuilder,
                  extraHeaderStartActions: widget.extraHeaderStartActions,
                  extraHeaderEndActions: widget.extraHeaderEndActions,
                ),
          );
        },
      ),
    );
  }
}
