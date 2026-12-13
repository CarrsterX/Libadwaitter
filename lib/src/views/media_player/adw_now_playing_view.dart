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

/// Universal ready-to-use GNOME Now Playing view built from atomic widgets.
///
/// Composes [AdwMediaPlayerScope], [AdwToolbarView], [AdwOverlaySplitView]
/// (for the collapsible [AdwMediaQueuePanel]), [AdwMediaArtwork],
/// [AdwMediaSeekBar], and [AdwMediaTransportControls] wired to
/// [AdwMediaPlayerController] and [AdwMediaSession].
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
      if (widget.controller == null && _ownedController == null) {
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
    return <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.space):
          controller.togglePlayPause,
      const SingleActivator(LogicalKeyboardKey.arrowRight):
          () => controller.seekRelative(widget.config.seekStep),
      const SingleActivator(LogicalKeyboardKey.arrowLeft):
          () => controller.seekRelative(-widget.config.seekStep),
      const SingleActivator(LogicalKeyboardKey.keyN, control: true):
          controller.next,
      const SingleActivator(LogicalKeyboardKey.keyP, control: true):
          controller.previous,
      const SingleActivator(LogicalKeyboardKey.keyM): controller.toggleMute,
      const SingleActivator(LogicalKeyboardKey.keyQ): controller.toggleQueue,
    };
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 20,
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
            final hideHeaderQueueButton =
                sidebarCoversHeader && controller.showQueue;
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
                              IgnorePointer(
                                ignoring: hideHeaderQueueButton,
                                child: AnimatedOpacity(
                                  opacity: hideHeaderQueueButton ? 0.0 : 1.0,
                                  duration: AdwCurves.resolve(
                                    context,
                                    AdwCurves.normalDuration,
                                  ),
                                  curve: AdwCurves.standard,
                                  child: AdwButton.flat(
                                    isChecked: controller.showQueue,
                                    onPressed: controller.toggleQueue,
                                    child: config.icons.resolveQueue(context),
                                  ),
                                ),
                              ),
                            if (config.extraMenuItems.isNotEmpty)
                              Builder(
                                builder: (menuContext) => AdwButton.flat(
                                  onPressed: () {
                                    final box =
                                        menuContext.findRenderObject()
                                            as RenderBox?;
                                    if (box == null) return;
                                    final anchorRect =
                                        box.localToGlobal(Offset.zero) &
                                        box.size;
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
            final queueWidget =
                widget.queuePanel ??
                AdwMediaQueuePanel(showCloseButton: sidebarCoversHeader);

            if (sidebarCoversHeader) {
              return AdwOverlaySplitView(
                sidebarPosition: AdwSplitViewPosition.end,
                collapsed: isMobile,
                collapsedMode: AdwSplitViewCollapsedMode.bottom,
                elevatedSidebar: config.elevatedQueuePanel,
                autoHideOnCollapse: false,
                collapsedBottomHeightFraction: config.queueBottomHeightFraction,
                showSidebar: controller.showQueue,
                onShowSidebarChanged: controller.setShowQueue,
                sidebarWidth: config.queuePanelWidth,
                sidebar: queueWidget,
                content: AdwToolbarView(
                  topBarStyle: topBarStyle,
                  topBar: topBar,
                  content: stage,
                ),
              );
            }

            return AdwToolbarView(
              topBarStyle: topBarStyle,
              topBar: topBar,
              content: AdwOverlaySplitView(
                sidebarPosition: AdwSplitViewPosition.end,
                collapsed: isMobile,
                collapsedMode: AdwSplitViewCollapsedMode.bottom,
                elevatedSidebar: config.elevatedQueuePanel,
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
      content = CallbackShortcuts(
        bindings: _buildShortcuts(controller),
        child: Focus(autofocus: true, child: content),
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
