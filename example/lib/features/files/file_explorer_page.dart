import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

/// Opens a GNOME Files (`Nautilus`) window on desktop OSes (Linux/Windows/macOS)
/// or pushes a full-screen Files route on mobile/Web.
AdwSubWindowHandle openFilesDemoWindow(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return AdwSubWindowManager.instance.openWindow(
    context: context,
    size: const Size(960, 640),
    title: l10n.pageFiles,
    delegateSafeAreaToChild: true,
    builder: (context, handle) => _FilesWindowContent(
      windowHandle: handle,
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

  const _FilesWindowContent({
    required this.windowHandle,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
          nameLabel: l10n.filesNameLabel,
          removeLabel: l10n.filesRemove,
          mountLabel: l10n.filesMount,
          unmountLabel: l10n.filesUnmount,
          ejectLabel: l10n.filesEject,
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
          runLabel: l10n.filesRun,
          runAsAdminLabel: l10n.filesRunAsAdmin,
          runInTerminalLabel: l10n.filesRunInTerminal,
          runInTerminalAsAdminLabel: l10n.filesRunInTerminalAsAdmin,
          openInTerminalLabel: l10n.filesOpenInTerminal,
          showInFileManagerLabel: l10n.filesShowInFileManager,
          createShortcutLabel: l10n.filesCreateShortcut,
          loadingActionsLabel: l10n.filesLoadingActions,
          noAppsAvailableLabel: l10n.filesNoAppsAvailable,
          noSystemActionsLabel: l10n.filesNoSystemActions,
          batchRenameConfirmLabel: l10n.filesBatchRenameConfirm,
          batchRenameTemplateModeLabel: l10n.filesBatchRenameTemplateMode,
          batchRenameReplaceModeLabel: l10n.filesBatchRenameReplaceMode,
          batchRenameAddLabel: l10n.filesBatchRenameAdd,
          batchRenameOriginalNameToken: l10n.filesBatchRenameOriginalNameToken,
          batchRenameOriginalNameLabel: l10n.filesBatchRenameOriginalNameLabel,
          batchRenameAutoNumbersLabel: l10n.filesBatchRenameAutoNumbers,
          batchRenameDateLabel: l10n.filesBatchRenameDate,
          batchRenameExistingTextLabel: l10n.filesBatchRenameExistingText,
          batchRenameReplaceWithLabel: l10n.filesBatchRenameReplaceWith,
          batchRenameErrorEmptyLabel: l10n.filesBatchRenameErrorEmpty,
          batchRenameErrorSlashesLabel: l10n.filesBatchRenameErrorSlashes,
          batchRenameErrorDuplicateBuilder: (name) =>
              l10n.filesBatchRenameErrorDuplicate(name),
          batchRenameErrorExistsBuilder: (name) =>
              l10n.filesBatchRenameErrorExists(name),
          batchRenameTitleBuilder: (count, folderCount) {
            if (folderCount == count) {
              return l10n.filesBatchRenameTitleFolders(count);
            }
            if (folderCount == 0) {
              return l10n.filesBatchRenameTitleFiles(count);
            }
            return l10n.filesBatchRenameTitleMixed(count);
          },
          toastOpenedBuilder: l10n.filesToastOpened,
          toastFolderNotFoundBuilder: l10n.filesToastFolderNotFound,
          toastCreateDocumentFailedBuilder: l10n.filesToastCreateDocFailed,
          toastCreateFolderFailedBuilder: l10n.filesToastCreateFolderFailed,
          toastRenamedSingleBuilder: l10n.filesToastRenamedSingle,
          toastRenamedMultipleBuilder: l10n.filesToastRenamedMultiple,
          toastRenamedPartialBuilder: l10n.filesToastRenamedPartial,
          toastRenameFailedBuilder: l10n.filesToastRenameFailed,
          toastDeletedSingleBuilder: l10n.filesToastDeletedSingle,
          toastDeletedMultipleBuilder: l10n.filesToastDeletedMultiple,
          toastDeletedPartialBuilder: l10n.filesToastDeletedPartial,
          toastDeleteFailedBuilder: l10n.filesToastDeleteFailed,
          toastMovedToTrashSingleBuilder: l10n.filesToastMovedToTrashSingle,
          toastMovedToTrashMultipleBuilder: l10n.filesToastMovedToTrashMultiple,
          toastRestoredSingleBuilder: l10n.filesToastRestoredSingle,
          toastRestoredMultipleBuilder: l10n.filesToastRestoredMultiple,
          toastRestoredPartialBuilder: l10n.filesToastRestoredPartial,
          toastRestoreFailedBuilder: l10n.filesToastRestoreFailed,
          toastUnableToRestoreSingleBuilder:
              l10n.filesToastUnableToRestoreSingle,
          toastUnableToRestoreMultiple: l10n.filesToastUnableToRestoreMultiple,
          toastTrashEmptied: l10n.filesToastTrashEmptied,
          toastEmptyTrashFailedBuilder: l10n.filesToastEmptyTrashFailed,
          toastImportedBuilder: (count) => count == 1
              ? l10n.filesToastImportedSingle
              : l10n.filesToastImported(count),
          toastImportFailedBuilder: l10n.filesToastImportFailed,
          toastExportedBuilder: l10n.filesToastExported,
          toastExportFailedBuilder: l10n.filesToastExportFailed,
          toastPasteFailedBuilder: l10n.filesToastPasteFailed,
          toastMovedItemsBuilder: (count, destination) => count == 1
              ? l10n.filesToastMovedSingle(destination)
              : l10n.filesToastMovedMultiple(count, destination),
          toastAlreadyInFolder: l10n.filesToastAlreadyInFolder,
          toastSavedDroppedTextBuilder: l10n.filesToastSavedDroppedText,
          toastMoveFailedBuilder: l10n.filesToastMoveFailed,
          toastMountFailedBuilder: l10n.filesToastMountFailed,
          toastNoMountPointBuilder: l10n.filesToastNoMountPoint,
          toastUnmountFailedBuilder: l10n.filesToastUnmountFailed,
          toastUnmountedBuilder: l10n.filesToastUnmounted,
          toastEjectFailedBuilder: l10n.filesToastEjectFailed,
          toastEjectedBuilder: l10n.filesToastEjected,
          folderNameSlashesError: l10n.filesErrorFolderSlashes,
          nameSlashesError: l10n.filesErrorNameSlashes,
          itemExistsError: l10n.filesErrorItemExists,
          deleteDialogTitleSingleBuilder: l10n.filesDeleteTitleSingle,
          deleteDialogTitleMultipleBuilder: l10n.filesDeleteTitleMultiple,
          deleteDialogBodyFile: l10n.filesDeleteBodyFile,
          deleteDialogBodyFolder: l10n.filesDeleteBodyFolder,
          deleteDialogBodyMultipleBuilder: l10n.filesDeleteBodyMultiple,
          propertiesTypeFolder: l10n.filesTypeFolder,
          propertiesTypeFile: l10n.filesTypeFile,
          propertiesUnknown: l10n.filesUnknown,
          propertiesItemCountBuilder: (count) => count == 1
              ? l10n.filesItemCountSingle
              : l10n.filesItemCountMultiple(count),
          statusSelectedFolderBuilder: l10n.filesStatusSelectedFolder,
          statusSelectedFileBuilder: l10n.filesStatusSelectedFile,
          statusSelectedFoldersBuilder: l10n.filesStatusSelectedFolders,
          statusSelectedFilesBuilder: l10n.filesStatusSelectedFiles,
          statusSelectedMixedBuilder: l10n.filesStatusSelectedMixed,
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
          networkIcon:
              const AdwIcon(AdwIcons.network_server_symbolic, size: 15),
          refreshIcon: const AdwIcon(AdwIcons.view_refresh_symbolic, size: 15),
          trashIcon: const AdwIcon(AdwIcons.user_trash_symbolic, size: 16),
          trashFullIcon:
              const AdwIcon(AdwIcons.user_trash_full_symbolic, size: 16),
          viewGridIcon: const AdwViewGridIcon(size: 16),
          viewListIcon: const AdwIcon(AdwIcons.view_list_symbolic, size: 16),
          folderIcon: const AdwIcon(AdwIcons.folder_symbolic, size: 72),
          homeIcon: const AdwIcon(AdwIcons.user_home_symbolic, size: 15),
          desktopIcon: const AdwIcon(AdwIcons.user_desktop_symbolic, size: 15),
          documentsIcon:
              const AdwIcon(AdwIcons.folder_documents_symbolic, size: 15),
          downloadsIcon:
              const AdwIcon(AdwIcons.folder_download_symbolic, size: 15),
          musicIcon: const AdwIcon(AdwIcons.folder_music_symbolic, size: 15),
          picturesIcon:
              const AdwIcon(AdwIcons.folder_pictures_symbolic, size: 15),
          videosIcon: const AdwIcon(AdwIcons.folder_videos_symbolic, size: 15),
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
