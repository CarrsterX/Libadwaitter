import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_storage.dart';
import 'adw_file_entry.dart';
import 'adw_file_menus.dart';
import 'adw_file_storage_widgets.dart';
import 'adw_file_view_config.dart';
import 'adw_file_view_controller.dart';
import 'adw_file_view_scope.dart';

/// Atomic GNOME Files sidebar showing quick-access Places and Storage Devices.
class AdwFileSidebar extends StatefulWidget {
  final AdwFileViewController? controller;
  final AdwFileViewConfig? config;
  final bool showWindowControls;
  final bool isOverlay;
  final List<Widget> extraSections;
  final Widget Function(BuildContext context, AdwStorageVolume volume)?
      volumeTileBuilder;

  const AdwFileSidebar({
    super.key,
    this.controller,
    this.config,
    this.showWindowControls = false,
    this.isOverlay = false,
    this.extraSections = const [],
    this.volumeTileBuilder,
  });

  @override
  State<AdwFileSidebar> createState() => _AdwFileSidebarState();
}

class _AdwFileSidebarState extends State<AdwFileSidebar> {
  final GlobalKey _menuButtonKey = GlobalKey();

  Widget _resolvePlaceIcon(
    BuildContext context,
    AdwFilePlace place,
    AdwFileViewConfig config,
  ) {
    final Widget rawIcon = place.icon ??
        switch (place.kind) {
          AdwFilePlaceKind.home => config.icons.resolveHome(context, size: 16),
          AdwFilePlaceKind.drive => config.icons.resolveDrive(context, size: 16),
          _ => config.icons.resolveFolder(context, size: 16),
        };
    return SizedBox(
      width: 16,
      height: 16,
      child: FittedBox(
        fit: BoxFit.contain,
        child: rawIcon,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwFileViewScope.maybeOf(context);
    final controller = widget.controller ?? scope!.controller;
    final config = widget.config ?? scope?.config ?? const AdwFileViewConfig();
    final theme = AdwTheme.of(context);
    final activePath = controller.activeTab?.currentPath ?? '';
    final places = controller.backend.getQuickPlaces();

    return AdwToolbarView(
      topSafeArea: false,
      bottomSafeArea: false,
      topBar: AdwHeaderBar(
        isFlat: true,
        showWindowControls: widget.showWindowControls,
        showStartWindowControls: widget.showWindowControls,
        showEndWindowControls: false,
        start: config.enableStorageVolumes
            ? AdwButton.flat(
                width: 34,
                height: 34,
                padding: EdgeInsets.zero,
                onPressed: controller.refreshVolumes,
                child: config.icons.resolveRefresh(context, size: 15),
              )
            : null,
        title: Text(config.labels.defaultTitle),
        end: (config.enableTabs || config.extraMenuItems != null)
            ? AdwButton.flat(
                key: _menuButtonKey,
                width: 34,
                height: 34,
                padding: EdgeInsets.zero,
                onPressed: () => showAdwFilePrimaryMenu(
                  context,
                  anchorKey: _menuButtonKey,
                  controller: controller,
                  config: config,
                ),
                child: config.icons.resolveMenu(context),
              )
            : null,
      ),
      content: AdwSidebar(
        sections: [
          AdwSidebarSection(
            title: (AdwFileViewScope.maybeOf(context)?.config ??
                    const AdwFileViewConfig())
                .labels
                .placesLabel,
            items: [
              for (final place in places)
                AdwSidebarItem(
                  icon: _resolvePlaceIcon(context, place, config),
                  title: Text(
                    place.label == 'Internal Storage'
                        ? config.labels.internalStorageLabel
                        : place.label,
                  ),
                  isSelected: activePath == place.path,
                  onTap: () {
                    final page = controller.tabController.selectedPage;
                    final tab = controller.activeTab;
                    if (page != null && tab != null) {
                      controller.navigateTabTo(page, tab, place.path);
                    }
                    if (widget.isOverlay) {
                      controller.setSidebarVisible(false, collapsed: true);
                    }
                  },
                ),
            ],
          ),
          if (config.enableStorageVolumes)
            AdwSidebarSection(
              title: 'Devices',
              items: controller.volumes.isEmpty
                  ? [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                        child: Text(
                          controller.loadingVolumes
                              ? 'Scanning drives…'
                              : 'No drives detected',
                          style: theme.typography.caption.copyWith(
                            color: theme.colors.secondaryForeground,
                          ),
                        ),
                      ),
                    ]
                  : [
                      for (final volume in controller.volumes)
                        widget.volumeTileBuilder != null
                            ? widget.volumeTileBuilder!(context, volume)
                            : AdwStorageVolumeTile(
                                volume: volume,
                                selected: volume.mountPoint != null &&
                                    activePath == volume.mountPoint,
                                showCapacity: config.showVolumeCapacity,
                                showSpaceBar: config.showVolumeSpaceBar,
                                onTap: () {
                                  controller.mountAndOpenVolume(volume);
                                  if (widget.isOverlay) {
                                    controller.setSidebarVisible(
                                      false,
                                      collapsed: true,
                                    );
                                  }
                                },
                                onMount: () {
                                  controller.mountAndOpenVolume(volume);
                                  if (widget.isOverlay) {
                                    controller.setSidebarVisible(
                                      false,
                                      collapsed: true,
                                    );
                                  }
                                },
                                onUnmount: volume.canUnmount
                                    ? () => controller.unmountVolume(volume)
                                    : null,
                                onEject: volume.canEject
                                    ? () => controller.ejectVolume(volume)
                                    : null,
                              ),
                    ],
            ),
          if (widget.extraSections.isNotEmpty)
            AdwSidebarSection(items: widget.extraSections),
        ],
      ),
    );
  }
}
