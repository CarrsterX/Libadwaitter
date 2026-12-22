import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

/// Opens a GNOME Files (`Nautilus`) window on desktop OSes (Linux/Windows/macOS)
/// or pushes a full-screen Files route on mobile/Web.
AdwSubWindowHandle openFilesDemoWindow(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return AdwSubWindowManager.instance.openWindow(
    size: const Size(960, 640),
    title: l10n.pageFiles,
    delegateSafeAreaToChild: true,
    builder: (context, handle) => _FilesWindowContent(
      windowHandle: handle,
      l10n: l10n,
    ),
  );
}

/// Launcher page for the GNOME Files (`Nautilus`) demo.
class FileExplorerPage extends StatelessWidget {
  const FileExplorerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    return AdwStatusPage(
      icon: AdwIcon(
        AdwIcons.folder_symbolic,
        size: 128,
        color: theme.colors.statusIconColor,
      ),
      title: Text(l10n.pageFiles),
      description: Text(l10n.filesDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => openFilesDemoWindow(context),
          child: Text(l10n.filesOpen),
        ),
      ),
    );
  }
}

class _FilesWindowContent extends StatelessWidget {
  final AdwSubWindowHandle windowHandle;
  final AppLocalizations l10n;

  const _FilesWindowContent({
    required this.windowHandle,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    return AdwFileView(
      windowHandle: windowHandle,
      config: AdwFileViewConfig(
        searchPlaceholder: l10n.filesSearchPlaceholder,
        untitledDocumentName: l10n.filesUntitledDoc,
        labels: AdwFileViewLabels(
          defaultTitle: l10n.pageFiles,
          emptyFolderTitle: l10n.filesEmptyFolderTitle,
          emptyFolderDescription: l10n.filesEmptyFolderDesc,
          searchEmptyTitle: l10n.searchNoResultsTitle,
          searchEmptyDescription: l10n.searchNoResultsDescription,
          newFolderLabel: l10n.filesNewFolder,
          newDocumentLabel: l10n.filesNewDocument,
          renameLabel: l10n.filesRename,
          placesLabel: l10n.filesPlaces,
          devicesLabel: l10n.filesDevices,
          scanningDrivesLabel: l10n.filesScanningDrives,
          noDrivesDetectedLabel: l10n.filesNoDrivesDetected,
          trashLabel: l10n.filesTrash,
          restoreFromTrashLabel: l10n.filesRestoreFromTrash,
          emptyTrashLabel: l10n.filesEmptyTrash,
          emptyTrashDialogTitle: l10n.filesEmptyTrashTitle,
          emptyTrashDialogBody: l10n.filesEmptyTrashBody,
          internalStorageLabel: l10n.filesInternalStorage,
          limitedStorageBannerTitle: l10n.filesLimitedStorageBannerTitle,
          limitedStorageBannerAction: l10n.filesLimitedStorageBannerAction,
          tabCountLabelBuilder: (count) => l10n.tabViewCount(count),
          sizeLabel: l10n.filesSize,
          modifiedLabel: l10n.filesModified,
          newFolderTitle: l10n.filesNewFolderTitle,
          renameTitle: l10n.filesRenameTitle,
          unableToOpenFolderTitle: l10n.filesUnableToOpenFolder,
          retryLabel: l10n.filesRetry,
          browseVirtualFolderLabel: l10n.filesBrowseVirtualFolder,
          folderNameLabel: l10n.filesFolderName,
          typeLabel: l10n.filesType,
          contentsLabel: l10n.filesContents,
          parentFolderLabel: l10n.filesParentFolder,
          newTabLabel: l10n.filesNewTab,
          showAllTabsLabel: l10n.filesShowAllTabs,
          importFilesLabel: l10n.filesImportFiles,
          openFolderLabel: l10n.filesOpenFolder,
          openWithLabel: l10n.filesOpenWith,
          systemActionsLabel: l10n.filesSystemActions,
          openInTerminalLabel: l10n.filesOpenInTerminal,
          showInFileManagerLabel: l10n.filesShowInFileManager,
          createShortcutLabel: l10n.filesCreateShortcut,
          loadingActionsLabel: l10n.filesLoadingActions,
          noAppsAvailableLabel: l10n.filesNoAppsAvailable,
          noSystemActionsLabel: l10n.filesNoSystemActions,
          reloadLabel: l10n.filesReload,
          lastModifiedLabel: l10n.filesLastModified,
          firstModifiedLabel: l10n.filesFirstModified,
          deleteLabel: l10n.filesDelete,
          propertiesLabel: l10n.filesProperties,
          showHiddenLabel: l10n.filesShowHidden,
          cancelLabel: l10n.alertDialogCancel,
          createLabel: l10n.filesCreate,
          saveLabel: l10n.alertDialogSave,
          iconSizeLabel: l10n.filesIconSize,
          sortLabel: l10n.filesSort,
          openLabel: l10n.filesOpenAction,
          openInNewTabLabel: l10n.filesOpenInNewTab,
          exportLabel: l10n.filesExport,
          shareLabel: l10n.filesShare,
          selectAllLabel: l10n.filesSelectAll,
          copyLabel: l10n.filesCopy,
          cutLabel: l10n.filesCut,
          pasteLabel: l10n.filesPaste,
        ),
        icons: AdwFileViewIcons(
          backIcon: const AdwIcon(AdwIcons.go_previous_symbolic, size: 16),
          forwardIcon: const AdwIcon(AdwIcons.go_next_symbolic, size: 16),
          menuIcon: const AdwIcon(AdwIcons.open_menu_symbolic, size: 16),
          moreIcon: const AdwIcon(AdwIcons.view_more_symbolic, size: 15),
          sidebarIcon: const AdwSidebarIcon(size: 16),
          closeIcon: const AdwIcon(AdwIcons.window_close_symbolic, size: 16),
          zoomInIcon: const AdwIcon(AdwIcons.zoom_in_symbolic, size: 15),
          zoomOutIcon: const AdwIcon(AdwIcons.zoom_out_symbolic, size: 15),
          usbIcon:
              const AdwIcon(AdwIcons.drive_removable_media_symbolic, size: 15),
          ejectIcon: const AdwIcon(AdwIcons.media_eject_symbolic, size: 14),
          opticalIcon: const AdwIcon(AdwIcons.drive_optical_symbolic, size: 15),
          networkIcon: const AdwIcon(AdwIcons.network_server_symbolic, size: 15),
          refreshIcon: const AdwIcon(AdwIcons.view_refresh_symbolic, size: 15),
          trashIcon: const AdwIcon(AdwIcons.user_trash_symbolic, size: 16),
          trashFullIcon:
              const AdwIcon(AdwIcons.user_trash_full_symbolic, size: 16),
          viewGridIcon: const AdwViewGridIcon(size: 16),
          viewListIcon: const AdwIcon(AdwIcons.view_list_symbolic, size: 16),
          folderIcon: const AdwIcon(AdwIcons.folder_symbolic, size: 72),
          homeIcon: const AdwIcon(AdwIcons.user_home_symbolic, size: 15),
          phoneIcon: const AdwIcon(AdwIcons.phone_symbolic, size: 15),
          driveIcon: const AdwIcon(AdwIcons.drive_harddisk_symbolic, size: 15),
          checkIcon: const AdwIcon(AdwIcons.object_select_symbolic, size: 15),
          warningIcon:
              const AdwIcon(AdwIcons.dialog_warning_symbolic, size: 72),
          entryIconBuilder: (context, entry, size) => AdwFullColorIcon(
            AdwFullColorIcons.forFileName(
              entry.name,
              isDirectory: entry.isDirectory,
              isSymlink: entry.isSymlink,
            ),
            size: size,
          ),
        ),
      ),
    );
  }
}
