import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_storage.dart';
import 'adw_file_entry.dart';
import 'adw_file_view_config.dart';
import 'adw_file_view_scope.dart';

/// Atomic sidebar tile for a disk partition or removable drive in [AdwFileView].
///
/// {@category Universal Views}
class AdwStorageVolumeTile extends StatelessWidget {
  final AdwStorageVolume volume;
  final bool selected;
  final bool showCapacity;
  final bool showSpaceBar;
  final Widget? icon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onMount;
  final VoidCallback? onUnmount;
  final VoidCallback? onEject;

  const AdwStorageVolumeTile({
    super.key,
    required this.volume,
    this.selected = false,
    this.showCapacity = false,
    this.showSpaceBar = false,
    this.icon,
    this.trailing,
    this.onTap,
    this.onMount,
    this.onUnmount,
    this.onEject,
  });

  Widget _resolveIcon(BuildContext context) {
    if (icon != null) return icon!;
    final icons = AdwFileViewScope.maybeOf(context)?.config.icons;
    if (icons != null) {
      return switch (volume.kind) {
        AdwStorageVolumeKind.removable => icons.resolveUsb(context, size: 16),
        AdwStorageVolumeKind.optical => icons.resolveOptical(context, size: 16),
        AdwStorageVolumeKind.network => icons.resolveNetwork(context, size: 16),
        AdwStorageVolumeKind.internal ||
        AdwStorageVolumeKind.virtual =>
          icons.resolveDrive(context, size: 16),
      };
    }
    return const SizedBox(width: 16, height: 16);
  }

  String _spaceLabel() {
    if (!volume.isMounted) {
      return volume.totalBytes > 0
          ? 'Not mounted · ${formatAdwFileSize(volume.totalBytes)}'
          : 'Not mounted';
    }
    if (volume.totalBytes <= 0) {
      return volume.fileSystem ?? 'Mounted';
    }
    return '${formatAdwFileSize(volume.freeBytes)} free of ${formatAdwFileSize(volume.totalBytes)}';
  }

  Widget? _resolveTrailing(BuildContext context) {
    if (trailing != null) return trailing;
    final icons = AdwFileViewScope.maybeOf(context)?.config.icons;
    final ejectIcon = icons?.resolveEject(context, size: 14) ??
        const SizedBox(width: 14, height: 14);
    if (volume.isMounted && volume.canEject && onEject != null) {
      return AdwButton.flat(
        width: 26,
        height: 26,
        padding: EdgeInsets.zero,
        onPressed: onEject,
        child: ejectIcon,
      );
    }
    if (volume.canUnmount && onUnmount != null) {
      return AdwButton.flat(
        width: 26,
        height: 26,
        padding: EdgeInsets.zero,
        onPressed: onUnmount,
        child: ejectIcon,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final config =
        AdwFileViewScope.maybeOf(context)?.config ?? const AdwFileViewConfig();
    final volumeDisplayName = volume.name == 'Internal Storage'
        ? config.labels.internalStorageLabel
        : volume.name;
    final used = volume.usedFraction;
    final bool hasSpaceBar =
        showSpaceBar && volume.isMounted && volume.totalBytes > 0;
    final Widget titleWidget = (!showCapacity && !hasSpaceBar)
        ? Text(
            volumeDisplayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          )
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  volumeDisplayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (showCapacity) ...[
                  const SizedBox(height: 2),
                  Text(
                    _spaceLabel(),
                    style: theme.typography.caption.copyWith(
                      color: theme.colors.secondaryForeground,
                      fontSize: 11.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (hasSpaceBar) ...[
                  const SizedBox(height: 4),
                  AdwLevelBar(
                    value: used,
                    height: 4.0,
                    color: used >= 0.85
                        ? theme.colors.standaloneWarningColor
                        : theme.colors.accentColor,
                  ),
                ],
              ],
            ),
          );

    return AdwSidebarItem(
      icon: SizedBox(
        width: 16,
        height: 16,
        child: FittedBox(
          fit: BoxFit.contain,
          child: _resolveIcon(context),
        ),
      ),
      title: titleWidget,
      trailing: _resolveTrailing(context),
      isSelected: selected,
      onTap: onTap ?? (volume.canMount ? onMount : null),
    );
  }
}
