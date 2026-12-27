import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

/// Opens a GNOME Document Viewer window on desktop OSes or pushes a
/// full-screen route on mobile/Web.
AdwSubWindowHandle openDocumentViewerDemoWindow(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return AdwSubWindowManager.instance.openWindow(
    context: context,
    size: const Size(980, 680),
    title: l10n.pageDocumentViewer,
    delegateSafeAreaToChild: true,
    builder: (context, handle) => _DocumentViewerWindowContent(
      windowHandle: handle,
    ),
  );
}

/// Launcher page for the universal `AdwDocumentView` demo.
class DocumentViewerPage extends StatelessWidget {
  const DocumentViewerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    return AdwStatusPage(
      icon: AdwIcon(
        AdwIcons.help_contents_symbolic,
        size: 128,
        color: theme.colors.statusIconColor,
      ),
      title: Text(l10n.pageDocumentViewer),
      description: Text(l10n.documentViewerDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => openDocumentViewerDemoWindow(context),
          child: Text(l10n.documentViewerOpen),
        ),
      ),
    );
  }
}

class _DocumentViewerWindowContent extends StatefulWidget {
  final AdwSubWindowHandle windowHandle;

  const _DocumentViewerWindowContent({
    required this.windowHandle,
  });

  @override
  State<_DocumentViewerWindowContent> createState() =>
      _DocumentViewerWindowContentState();
}

class _DocumentViewerWindowContentState
    extends State<_DocumentViewerWindowContent> {
  List<AdwDocumentItem>? _initialDocuments;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _initialDocuments ??= _buildSampleDocuments(AppLocalizations.of(context)!);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwDocumentView(
      windowHandle: widget.windowHandle,
      initialDocuments: _initialDocuments ?? const <AdwDocumentItem>[],
      onTapLink: (href, _) => AdwPortal.openUri(href),
      config: AdwDocumentViewConfig(
        labels: AdwDocumentViewLabels(
          defaultTitle: l10n.pageDocumentViewer,
          documentsTitle: l10n.docDocumentsTitle,
          outlineTitle: l10n.docOutlineTitle,
          emptyTitle: l10n.docEmptyTitle,
          emptyDescription: l10n.docEmptyDescription,
          searchPlaceholder: l10n.docSearchPlaceholder,
          noOutline: l10n.docNoOutline,
          openFileAction: l10n.docOpenFileAction,
          resetZoomAction: l10n.docResetZoomAction,
          matchesLabel: l10n.docMatchesLabel,
          searchResultsTitle: l10n.docSearchResultsTitle,
          noSearchResults: l10n.docNoSearchResults,
          searchEmptyQuery: l10n.docSearchEmptyQuery,
          unsupportedBinaryTitle: l10n.docUnsupportedBinaryTitle,
          unsupportedBinaryDescription: l10n.docUnsupportedBinaryDescription,
          openExternalAction: l10n.docOpenExternalAction,
          markdownOnlyMessage: l10n.docMarkdownOnlyMessage,
          contentsTabLabel: l10n.docContentsTabLabel,
          pagesTabLabel: l10n.docPagesTabLabel,
          noPages: l10n.docNoPages,
          pageLabelPrefix: l10n.docPageLabelPrefix,
        ),
        icons: const AdwDocumentViewIcons(
          backIcon: AdwIcon(AdwIcons.go_previous_symbolic, size: 16),
          sidebarIcon: AdwSidebarIcon(size: 16),
          tocIcon: AdwIcon(AdwIcons.view_list_symbolic, size: 16),
          pagesIcon: AdwIcon(AdwIcons.view_grid_symbolic, size: 16),
          searchIcon: AdwIcon(AdwIcons.edit_find_symbolic, size: 16),
          openIcon: AdwIcon(AdwIcons.document_open_symbolic, size: 16),
          zoomInIcon: AdwIcon(AdwIcons.zoom_in_symbolic, size: 16),
          zoomOutIcon: AdwIcon(AdwIcons.zoom_out_symbolic, size: 16),
          zoomResetIcon: AdwIcon(AdwIcons.zoom_original_symbolic, size: 16),
          copyIcon: AdwIcon(AdwIcons.edit_copy_symbolic, size: 14),
          copiedIcon: AdwIcon(AdwIcons.object_select_symbolic, size: 14),
          closeIcon: AdwIcon(AdwIcons.window_close_symbolic, size: 16),
          menuIcon: AdwIcon(AdwIcons.open_menu_symbolic, size: 16),
          documentIcon: AdwIcon(AdwIcons.text_x_generic_symbolic, size: 15),
          emptyIcon: AdwIcon(AdwIcons.help_contents_symbolic, size: 96),
        ),
      ),
    );
  }
}

List<AdwDocumentItem> _buildSampleDocuments(AppLocalizations l10n) => [
      AdwDocumentItem(
        id: 'libadwaitter-guide',
        title: 'Libadwaitter Guide',
        subtitle: l10n.docViewDemoSubtitle,
        content: '''
# Libadwaitter Guide

**Libadwaitter** brings the GNOME Libadwaita design system and native desktop integrations to Flutter across Linux, Windows, Android, and Web.

## Architecture

The ecosystem is split into clean layers:

- `packages/adwaitter`: Pure cross-platform UI primitives (`AdwTheme`, `AdwToolbarView`, `AdwOverlaySplitView`, `AdwMarkdownView`).
- `libadwaitter`: Native OS bridges (`AdwPortal`, `AdwPty`, `AdwMediaSession`) and ready-to-use universal views.
- `adwaitter_icons`: Symbolic GNOME icon font.

> [!TIP]
> Press `Ctrl+F` to search inside the active document, or `Ctrl++` / `Ctrl+-` to adjust text scale.

## Quick Example

```dart
AdwDocumentView(
  initialDocuments: [
    AdwDocumentItem(
      id: 'welcome',
      title: 'Welcome',
      content: '# Hello Adwaita',
    ),
  ],
)
```

## Adwaita Design System

Every widget adapts automatically to light and dark modes via `AdwTheme.of(context)`.

### Semantic Colors

| Token | Purpose |
| --- | --- |
| `accentColor` | Primary interactive highlights |
| `windowBackground` | Base window surface |
| `cardBackground` | Elevated cards and code blocks |
| `borderColor` | Subtle 1px separators |

> [!NOTE]
> `AdwMarkdownView` uses `AdwTypography` (`AdwaitaSans` and `AdwaitaMono`) with zero dependency on `material.dart`.

## Markdown Showcase

This section demonstrates the blocks supported by `AdwMarkdownView`. You can mix **bold**, *italic*, ***bold italic***, ~~strikethrough~~, `inline code`, and [internal links](#universal-views).

### Alerts

> [!WARNING]
> Always dispose custom controllers when embedding views manually.

### Universal Views

- [x] `AdwFileView`
- [x] `AdwConsoleView`
- [x] `AdwTextEditorView`
- [x] `AdwImageViewer`
- [x] `AdwMediaPlayerSheet`
- [x] `AdwDocumentView`
''',
      ),
    ];
