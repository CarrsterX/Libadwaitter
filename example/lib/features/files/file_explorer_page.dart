import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import 'file_entry.dart';

/// Opens a GNOME Files (`Nautilus`) window on desktop OSes (Linux/Windows/macOS)
/// or pushes a full-screen Files route on mobile/Web.
AdwSubWindowHandle openFilesDemoWindow() {
  return AdwSubWindowManager.instance.openWindow(
    size: const Size(960, 640),
    title: 'Files',
    delegateSafeAreaToChild: true,
    builder: (context, handle) => _FilesWindowContent(windowHandle: handle),
  );
}

/// Launcher page for the GNOME Files (`Nautilus`) demo.
class FileExplorerPage extends StatelessWidget {
  const FileExplorerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    return AdwStatusPage(
      icon: Icon(
        AdwIcons.folder_symbolic,
        size: 128,
        color: theme.colors.statusIconColor,
      ),
      title: const Text('Files'),
      description: const Text(
        'GNOME Files browser with tabs, path bar, grid/list views, and drag & drop',
      ),
      child: Center(
        child: AdwButton.pill(
          onPressed: openFilesDemoWindow,
          child: const Text('Open Files'),
        ),
      ),
    );
  }
}

class _FilesWindowContent extends StatelessWidget {
  final AdwSubWindowHandle windowHandle;

  const _FilesWindowContent({required this.windowHandle});

  @override
  Widget build(BuildContext context) {
    return AdwFileView(
      windowHandle: windowHandle,
      config: AdwFileViewConfig(
        icons: AdwFileViewIcons(
          backIcon: const Icon(AdwIcons.go_previous_symbolic, size: 16),
          forwardIcon: const Icon(AdwIcons.go_next_symbolic, size: 16),
          menuIcon: const Icon(AdwIcons.open_menu_symbolic, size: 16),
          moreIcon: const Icon(AdwIcons.view_more_symbolic, size: 15),
          sidebarIcon: const AdwSidebarIcon(size: 16),
          closeIcon: const Icon(AdwIcons.window_close_symbolic, size: 16),
          zoomInIcon: const Icon(AdwIcons.zoom_in_symbolic, size: 15),
          zoomOutIcon: const Icon(AdwIcons.zoom_out_symbolic, size: 15),
          usbIcon: const Icon(AdwIcons.drive_removable_media_symbolic, size: 15),
          ejectIcon: const Icon(AdwIcons.media_eject_symbolic, size: 14),
          opticalIcon: const Icon(AdwIcons.drive_optical_symbolic, size: 15),
          networkIcon: const Icon(AdwIcons.network_server_symbolic, size: 15),
          refreshIcon: const Icon(AdwIcons.view_refresh_symbolic, size: 15),
          viewGridIcon: const AdwViewGridIcon(size: 16),
          viewListIcon: const Icon(AdwIcons.view_list_symbolic, size: 16),
          folderIcon: const Icon(AdwIcons.folder_symbolic, size: 72),
          homeIcon: const Icon(AdwIcons.user_home_symbolic, size: 15),
          phoneIcon: const Icon(AdwIcons.phone_symbolic, size: 15),
          driveIcon: const Icon(AdwIcons.drive_harddisk_symbolic, size: 15),
          checkIcon: const Icon(AdwIcons.object_select_symbolic, size: 15),
          warningIcon: const Icon(AdwIcons.dialog_warning_symbolic, size: 72),
          entryIconBuilder: (context, entry, size) => AdwFullColorIcon(
            iconForEntry(entry),
            size: size,
          ),
        ),
      ),
    );
  }
}
