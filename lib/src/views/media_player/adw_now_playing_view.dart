import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'adw_media_artwork.dart';
import 'adw_media_player_backend.dart';
import 'adw_media_player_config.dart';
import 'adw_media_player_controller.dart';
import 'adw_media_player_scope.dart';
import 'adw_media_queue_panel.dart';
import 'adw_media_seek_bar.dart';
import 'adw_media_track.dart';
import 'adw_media_transport_controls.dart';
import 'adw_media_volume_button.dart';

/// Configurable keyboard shortcuts for [AdwNowPlayingView].
///
/// Each field defaults to [adwDefaultShortcut], which uses the platform-aware
/// GNOME media player default (`Cmd` on macOS, `Ctrl` elsewhere). Pass a
/// custom [ShortcutActivator] to replace a binding, or `null` to disable it.
class AdwMediaPlayerShortcuts {
  final ShortcutActivator? togglePlayPause;
  final ShortcutActivator? seekForward;
  final ShortcutActivator? seekBackward;
  final ShortcutActivator? nextTrack;
  final ShortcutActivator? previousTrack;
  final ShortcutActivator? toggleMute;
  final ShortcutActivator? toggleQueue;

  const AdwMediaPlayerShortcuts({
    this.togglePlayPause = adwDefaultShortcut,
    this.seekForward = adwDefaultShortcut,
    this.seekBackward = adwDefaultShortcut,
    this.nextTrack = adwDefaultShortcut,
    this.previousTrack = adwDefaultShortcut,
    this.toggleMute = adwDefaultShortcut,
    this.toggleQueue = adwDefaultShortcut,
  });
}

/// Universal ready-to-use GNOME Now Playing view built from atomic widgets.
///
/// Composes [AdwMediaPlayerScope], [AdwToolbarView], [AdwOverlaySplitView]
/// (for the collapsible [AdwMediaQueuePanel]), [AdwMediaArtwork],
/// [AdwMediaSeekBar], [AdwMediaTransportControls], and [AdwMediaVolumeButton]
/// wired to [AdwMediaPlayerController] and [AdwMediaSession].
///
/// **Use cases:** Standalone full-screen audio/media players, desktop music
/// windows, or as the expanded sheet inside [AdwMediaPlayerSheet].
///
/// ```dart
/// const AdwNowPlayingView()
/// ```
///
/// [AdwMediaPlayerController] and [AdwMediaSession].
///
/// {@category Universal Views}
class AdwNowPlayingView extends StatefulWidget {
  final AdwMediaPlayerController? controller;
  final AdwMediaPlayerConfig config;
  final AdwMediaPlayerBackend? backend;
  final List<AdwMediaTrack> initialTracks;
  final int initialIndex;
  final VoidCallback? onClose;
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

  /// Configurable keyboard shortcuts for built-in media player actions.
  final AdwMediaPlayerShortcuts shortcuts;

  /// Optional extra keyboard shortcuts merged into this view's
  /// [AdwShortcutScope] bindings (overrides matching defaults).
  final Map<ShortcutActivator, VoidCallback>? extraShortcuts;

  const AdwNowPlayingView({
    super.key,
    this.controller,
    this.config = const AdwMediaPlayerConfig(),
    this.backend,
    this.initialTracks = const [],
    this.initialIndex = 0,
    this.onClose,
    this.headerBar,
    this.queuePanel,
    this.seekBar,
    this.transportControls,
    this.volumeButton,
    this.artworkBuilder,
    this.emptyStateBuilder,
    this.extraHeaderStartActions = const [],
    this.extraHeaderEndActions = const [],
    this.shortcuts = const AdwMediaPlayerShortcuts(),
    this.extraShortcuts,
  });

  @override
  State<AdwNowPlayingView> createState() => _AdwNowPlayingViewState();
}

class _AdwNowPlayingViewState extends State<AdwNowPlayingView> {
  AdwMediaPlayerController? _ownedController;

  AdwMediaPlayerController get _effectiveController =>
      widget.controller ?? _ownedController!;

  @override
  void initState() {
    super.initState();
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
  }

  @override
  void didUpdateWidget(covariant AdwNowPlayingView oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    } else if (oldWidget.config != widget.config) {
      _effectiveController.updateConfig(widget.config);
    }
  }

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  Map<ShortcutActivator, VoidCallback> _buildShortcuts(
    AdwMediaPlayerController controller,
  ) {
    final shortcuts = widget.shortcuts;
    final bindings = <ShortcutActivator, VoidCallback>{};
    addAdwShortcut(
      bindings,
      shortcuts.togglePlayPause,
      const SingleActivator(LogicalKeyboardKey.space),
      controller.togglePlayPause,
    );
    addAdwShortcut(
      bindings,
      shortcuts.seekForward,
      const SingleActivator(LogicalKeyboardKey.arrowRight),
      () => controller.seekRelative(widget.config.seekStep),
    );
    addAdwShortcut(
      bindings,
      shortcuts.seekBackward,
      const SingleActivator(LogicalKeyboardKey.arrowLeft),
      () => controller.seekRelative(-widget.config.seekStep),
    );
    addAdwShortcut(
      bindings,
      shortcuts.nextTrack,
      adwPrimaryActivator(LogicalKeyboardKey.keyN),
      controller.next,
    );
    addAdwShortcut(
      bindings,
      shortcuts.previousTrack,
      adwPrimaryActivator(LogicalKeyboardKey.keyP),
      controller.previous,
    );
    addAdwShortcut(
      bindings,
      shortcuts.toggleMute,
      const SingleActivator(LogicalKeyboardKey.keyM),
      controller.toggleMute,
    );
    addAdwShortcut(
      bindings,
      shortcuts.toggleQueue,
      const SingleActivator(LogicalKeyboardKey.keyQ),
      controller.toggleQueue,
    );
    return bindings;
  }

  @override
  Widget build(BuildContext context) {
    final controller = _effectiveController;
    final config = widget.config;
    final theme = AdwTheme.of(context);

    Widget content = ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final track = controller.currentTrack;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isMobile =
                constraints.maxWidth < config.queueCollapseBreakpoint;

            final stage = controller.isEmpty
                ? (widget.emptyStateBuilder != null
                    ? widget.emptyStateBuilder!(context)
                    : Center(
                        child: AdwStatusPage(
                          icon: config.icons.resolveArtworkPlaceholder(
                            context,
                            size: 96,
                            color: theme.colors.statusIconColor,
                          ),
                          title: Text(config.labels.emptyTitle),
                          description: Text(config.labels.emptyDescription),
                        ),
                      ))
                : Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        20,
                        24,
                        20 + adwBottomSystemInset(context),
                      ),
                      child: AdwClamp(
                        maximumSize: 440,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: widget.artworkBuilder != null
                                  ? widget.artworkBuilder!(context, track)
                                  : AdwMediaArtwork(
                                      track: track,
                                      size: isMobile ? 180 : 220,
                                      borderRadius: 16,
                                      icons: config.icons,
                                    ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              track?.title ?? '',
                              textAlign: TextAlign.center,
                              style: theme.typography.title2,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (track?.artist != null || track?.album != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  [
                                    if (track?.artist != null) track!.artist!,
                                    if (track?.album != null) track!.album!,
                                  ].join(' — '),
                                  textAlign: TextAlign.center,
                                  style: theme.typography.body.copyWith(
                                    color: theme.colors.windowForeground
                                        .withValues(alpha: 0.65),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            const SizedBox(height: 24),
                            widget.seekBar ?? const AdwMediaSeekBar(),
                            const SizedBox(height: 16),
                            LayoutBuilder(
                              builder: (context, rowConstraints) => Row(
                                children: [
                                  if (config.showVolumeControl &&
                                      rowConstraints.maxWidth >= 340)
                                    const SizedBox(width: 36),
                                  Expanded(
                                    child: Center(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: widget.transportControls ??
                                            const AdwMediaTransportControls(),
                                      ),
                                    ),
                                  ),
                                  if (config.showVolumeControl)
                                    widget.volumeButton ??
                                        const AdwMediaVolumeButton(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );

            final sidebarCoversHeader =
                !config.elevatedHeaderBar && config.elevatedQueuePanel;
            final topBarStyle = config.elevatedHeaderBar
                ? AdwToolbarStyle.raised
                : AdwToolbarStyle.flat;
            final topBar = config.showHeaderBar
                ? (widget.headerBar ??
                    AdwHeaderBar(
                      showWindowControls: config.showWindowControls,
                      start: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.onClose != null)
                            AdwButton.flat(
                              onPressed: widget.onClose,
                              child: config.icons.resolveBack(context),
                            ),
                          ...widget.extraHeaderStartActions,
                        ],
                      ),
                      titleWidget: AdwWindowTitle(
                        title: track?.title ?? config.labels.defaultTitle,
                        subtitle: track?.artist,
                      ),
                      end: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ...widget.extraHeaderEndActions,
                          if (config.showQueueButton)
                            AdwButton.flat(
                              isChecked: controller.showQueue,
                              onPressed: controller.toggleQueue,
                              child: config.icons.resolveQueue(context),
                            ),
                          if (config.extraMenuItems.isNotEmpty)
                            Builder(
                              builder: (menuContext) => AdwButton.flat(
                                onPressed: () {
                                  final box = menuContext.findRenderObject()
                                      as RenderBox?;
                                  if (box == null) return;
                                  final anchorRect =
                                      box.localToGlobal(Offset.zero) & box.size;
                                  showAdwPopover(
                                    context: menuContext,
                                    anchorRect: anchorRect,
                                    builder: (popoverContext, handle) =>
                                        AdwPopoverSurface(
                                      arrowSide: AdwPopoverArrowSide.top,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: config.extraMenuItems,
                                      ),
                                    ),
                                  );
                                },
                                child: config.icons.resolveMenu(context),
                              ),
                            ),
                        ],
                      ),
                    ))
                : null;
            final queueWidget = widget.queuePanel ??
                AdwMediaQueuePanel(showCloseButton: sidebarCoversHeader);

            if (sidebarCoversHeader) {
              return AdwOverlaySplitView(
                sidebarPosition: AdwSplitViewPosition.end,
                collapsed: isMobile,
                collapsedMode: AdwSplitViewCollapsedMode.bottom,
                elevatedSidebar: config.elevatedQueuePanel,
                enableHideGesture: true,
                autoHideOnCollapse: false,
                collapsedBottomHeightFraction: config.queueBottomHeightFraction,
                showSidebar: controller.showQueue,
                onShowSidebarChanged: controller.setShowQueue,
                sidebarWidth: config.queuePanelWidth,
                sidebar: queueWidget,
                content: AdwToolbarView(
                  topBarStyle: topBarStyle,
                  bottomSafeArea: false,
                  topBar: topBar,
                  content: stage,
                ),
              );
            }

            return AdwToolbarView(
              topBarStyle: topBarStyle,
              bottomSafeArea: false,
              topBar: topBar,
              content: AdwOverlaySplitView(
                sidebarPosition: AdwSplitViewPosition.end,
                collapsed: isMobile,
                collapsedMode: AdwSplitViewCollapsedMode.bottom,
                elevatedSidebar: config.elevatedQueuePanel,
                enableHideGesture: true,
                autoHideOnCollapse: false,
                collapsedBottomHeightFraction: config.queueBottomHeightFraction,
                showSidebar: controller.showQueue,
                onShowSidebarChanged: controller.setShowQueue,
                sidebarWidth: config.queuePanelWidth,
                sidebar: queueWidget,
                content: stage,
              ),
            );
          },
        );
      },
    );

    if (config.enableKeyboardShortcuts) {
      content = AdwShortcutScope(
        debugLabel: 'AdwNowPlayingView',
        bindings: _buildShortcuts(controller),
        extraShortcuts: widget.extraShortcuts,
        child: content,
      );
    }

    return AdwMediaPlayerScope(
      controller: controller,
      config: config,
      onClose: widget.onClose,
      child: content,
    );
  }
}
