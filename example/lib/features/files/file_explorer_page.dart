import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import 'file_entry.dart';

/// Alias for [AdwFileViewController] used by the demo window.
typedef FileExplorerController = AdwFileViewController;

/// Thin demo wrapper around [AdwFileView] injecting `adwaitter_icons`.
class FileExplorerPage extends StatelessWidget {
  final FileExplorerController? controller;

  const FileExplorerPage({super.key, this.controller});

  @override
  Widget build(BuildContext context) {
    return AdwFileView(
      controller: controller,
      config: AdwFileViewConfig(
        icons: AdwFileViewIcons(
          backIcon: const Icon(AdwIcons.go_previous_symbolic, size: 16),
          forwardIcon: const Icon(AdwIcons.go_next_symbolic, size: 16),
          menuIcon: const Icon(AdwIcons.open_menu_symbolic, size: 16),
          moreIcon: const Icon(AdwIcons.view_more_symbolic, size: 15),
          sidebarIcon: const Icon(AdwIcons.sidebar_show_symbolic, size: 16),
          zoomInIcon: const Icon(AdwIcons.zoom_in_symbolic, size: 15),
          zoomOutIcon: const Icon(AdwIcons.zoom_out_symbolic, size: 15),
          viewGridIcon: const Icon(AdwIcons.view_grid_symbolic, size: 16),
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
