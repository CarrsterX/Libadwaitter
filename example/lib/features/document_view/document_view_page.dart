import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

/// Opens a GNOME Document Viewer window on desktop OSes or pushes a
/// full-screen route on mobile/Web.
AdwSubWindowHandle openDocumentViewerDemoWindow() {
  return AdwSubWindowManager.instance.openWindow(
    size: const Size(980, 680),
    title: 'Document Viewer',
    delegateSafeAreaToChild: true,
    builder: (context, handle) =>
        _DocumentViewerWindowContent(windowHandle: handle),
  );
}

/// Launcher page for the universal `AdwDocumentView` demo.
class DocumentViewerPage extends StatelessWidget {
  const DocumentViewerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    return AdwStatusPage(
      icon: Icon(
        AdwIcons.help_contents_symbolic,
        size: 128,
        color: theme.colors.statusIconColor,
      ),
      title: const Text('Document Viewer'),
      description: const Text(
        'Universal AdwDocumentView (AdwMarkdownView + AdwDocumentSidebar + AdwDocumentSearchBar) integrated with AdwTheme',
      ),
      child: Center(
        child: AdwButton.pill(
          onPressed: openDocumentViewerDemoWindow,
          child: const Text('Open Document Viewer'),
        ),
      ),
    );
  }
}

class _DocumentViewerWindowContent extends StatelessWidget {
  final AdwSubWindowHandle windowHandle;

  const _DocumentViewerWindowContent({required this.windowHandle});

  @override
  Widget build(BuildContext context) {
    return AdwDocumentView(
      windowHandle: windowHandle,
      initialDocuments: _sampleDocuments,
      config: const AdwDocumentViewConfig(
        icons: AdwDocumentViewIcons(
          backIcon: AdwIcon(AdwIcons.go_previous_symbolic, size: 16),
          sidebarIcon: AdwSidebarIcon(size: 16),
          tocIcon: AdwIcon(AdwIcons.view_list_symbolic, size: 16),
          searchIcon: AdwIcon(AdwIcons.edit_find_symbolic, size: 16),
          openIcon: AdwIcon(AdwIcons.document_open_symbolic, size: 16),
          zoomInIcon: AdwIcon(AdwIcons.zoom_in_symbolic, size: 16),
          zoomOutIcon: AdwIcon(AdwIcons.zoom_out_symbolic, size: 16),
          zoomResetIcon: AdwIcon(AdwIcons.zoom_original_symbolic, size: 16),
          copyIcon: AdwIcon(AdwIcons.edit_copy_symbolic, size: 14),
          closeIcon: AdwIcon(AdwIcons.window_close_symbolic, size: 16),
          menuIcon: AdwIcon(AdwIcons.open_menu_symbolic, size: 16),
          documentIcon: AdwIcon(AdwIcons.text_x_generic_symbolic, size: 15),
          emptyIcon: AdwIcon(AdwIcons.help_contents_symbolic, size: 96),
        ),
      ),
    );
  }
}

const List<AdwDocumentItem> _sampleDocuments = [
  AdwDocumentItem(
    id: 'getting-started',
    title: 'Getting Started',
    subtitle: 'Libadwaitter Documentation',
    content: '''
# Getting Started with Libadwaitter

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
''',
  ),
  AdwDocumentItem(
    id: 'design-system',
    title: 'Adwaita Design System',
    subtitle: 'HIG & Theming',
    content: '''
# Adwaita Design System

Every widget adapts automatically to light and dark modes via `AdwTheme.of(context)`.

## Semantic Colors

| Token | Purpose |
| --- | --- |
| `accentColor` | Primary interactive highlights |
| `windowBackground` | Base window surface |
| `cardBackground` | Elevated cards and code blocks |
| `borderColor` | Subtle 1px separators |

> [!NOTE]
> `AdwMarkdownView` uses `AdwTypography` (`AdwaitaSans` and `AdwaitaMono`) with zero dependency on `material.dart`.
''',
  ),
  AdwDocumentItem(
    id: 'markdown-showcase',
    title: 'Markdown Showcase',
    subtitle: 'Supported Syntax',
    content: '''
# Markdown Showcase

This page demonstrates the blocks supported by `AdwMarkdownView`.

## Inline Formatting

You can mix **bold**, *italic*, ***bold italic***, ~~strikethrough~~, `inline code`, and [internal links](#tasks).

## Alerts

> [!WARNING]
> Always dispose custom controllers when embedding views manually.

## Tasks

- [x] `AdwFileView`
- [x] `AdwConsoleView`
- [x] `AdwTextEditorView`
- [x] `AdwImageViewer`
- [x] `AdwMediaPlayerSheet`
- [x] `AdwDocumentView`
''',
  ),
];
