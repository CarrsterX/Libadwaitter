import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

/// Opens a GNOME Text Editor window on desktop OSes (Linux/Windows/macOS)
/// or pushes a full-screen Text Editor route on mobile/Web.
AdwSubWindowHandle openTextEditorDemoWindow(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return AdwSubWindowManager.instance.openWindow(
    context: context,
    size: const Size(860, 620),
    title: l10n.pageTextEditor,
    delegateSafeAreaToChild: true,
    builder: (context, handle) => _TextEditorWindowContent(
      windowHandle: handle,
    ),
  );
}

/// Launcher page for the GNOME Text Editor demo.
class TextEditorPage extends StatelessWidget {
  const TextEditorPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    return AdwStatusPage(
      icon: AdwIcon(
        AdwIcons.accessories_text_editor_symbolic,
        size: 128,
        color: theme.colors.statusIconColor,
      ),
      title: Text(l10n.pageTextEditor),
      description: Text(l10n.textEditorDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => openTextEditorDemoWindow(context),
          child: Text(l10n.textEditorOpen),
        ),
      ),
    );
  }
}

class _TextEditorWindowContent extends StatelessWidget {
  final AdwSubWindowHandle windowHandle;

  const _TextEditorWindowContent({
    required this.windowHandle,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwTextEditorView(
      windowHandle: windowHandle,
      initialTitle: 'Welcome.txt',
      initialContent: '''Welcome to GNOME Text Editor (AdwTextEditorView)!

This universal view is built from atomic widgets in libadwaitter:
- AdwSourceView (line numbers, right margin guide, Tab indentation, search highlights)
- AdwTextEditorHeaderBar (Open, New Tab, Save, Find, Zoom, View Options)
- AdwTextEditorFindBar (Find & Replace with match counter and case sensitivity)
- AdwTextEditorStatusBar (Ln/Col, Spaces/Tabs, Modified badge, UTF-8)

Try editing this text, pressing Ctrl+F to search, or Ctrl+N for a new tab.
''',
      config: AdwTextEditorConfig(
        untitledDocumentPrefix: l10n.filesUntitledDoc,
        labels: AdwTextEditorLabels(
          tabCountLabelBuilder: (count) => l10n.tabViewCount(count),
          defaultTitle: l10n.pageTextEditor,
          newTabLabel: l10n.shortcutsNewTab,
          showAllTabsLabel: l10n.textEditorShowAllTabs,
          openLabel: l10n.editorOpen,
          saveLabel: l10n.alertDialogSave,
          saveAsLabel: l10n.textEditorSaveAs,
          findReplaceLabel: l10n.editorFindReplace,
          displayLineNumbersLabel: l10n.textEditorDisplayLineNumbers,
          textWrappingLabel: l10n.textEditorTextWrapping,
          highlightCurrentLineLabel: l10n.textEditorHighlightCurrentLine,
          displayRightMarginLabel: l10n.textEditorDisplayRightMargin,
          findPlaceholder: l10n.textEditorFindPlaceholder,
          replacePlaceholder: l10n.textEditorReplacePlaceholder,
          replaceLabel: l10n.textEditorReplace,
          replaceAllLabel: l10n.textEditorReplaceAll,
          saveChangesTitle: l10n.textEditorSaveChangesTitle,
          cancelLabel: l10n.textEditorCancel,
          discardLabel: l10n.textEditorDiscard,
          modifiedLabel: l10n.editorModified,
          cursorPositionLabelBuilder: (line, column) =>
              l10n.textEditorCursorPos(line, column),
          indentationLabelBuilder: (useSpaces, tabWidth) => useSpaces
              ? l10n.textEditorSpaces(tabWidth)
              : l10n.textEditorTabs(tabWidth),
        ),
        icons: const AdwTextEditorIcons(
          backIcon: AdwIcon(AdwIcons.go_previous_symbolic, size: 16),
          openIcon: AdwIcon(AdwIcons.document_open_symbolic, size: 16),
          newTabIcon: AdwTabNewIcon(size: 16),
          saveIcon: AdwIcon(AdwIcons.document_save_symbolic, size: 16),
          searchIcon: AdwIcon(AdwIcons.edit_find_symbolic, size: 16),
          menuIcon: AdwIcon(AdwIcons.open_menu_symbolic, size: 16),
          closeIcon: AdwIcon(AdwIcons.window_close_symbolic, size: 16),
          replaceIcon: AdwIcon(AdwIcons.edit_find_replace_symbolic, size: 16),
          previousMatchIcon: AdwIcon(AdwIcons.go_up_symbolic, size: 16),
          nextMatchIcon: AdwIcon(AdwIcons.go_down_symbolic, size: 16),
          zoomInIcon: AdwIcon(AdwIcons.zoom_in_symbolic, size: 16),
          zoomOutIcon: AdwIcon(AdwIcons.zoom_out_symbolic, size: 16),
          sidebarIcon: AdwSidebarIcon(size: 16),
          checkIcon: AdwIcon(AdwIcons.object_select_symbolic, size: 16),
        ),
      ),
    );
  }
}
