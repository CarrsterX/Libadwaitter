import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

/// Opens a GNOME Text Editor window on desktop OSes (Linux/Windows/macOS)
/// or pushes a full-screen Text Editor route on mobile/Web.
AdwSubWindowHandle openTextEditorDemoWindow(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return AdwSubWindowManager.instance.openWindow(
    size: const Size(860, 620),
    title: l10n.pageTextEditor,
    delegateSafeAreaToChild: true,
    builder: (context, handle) => _TextEditorWindowContent(
      windowHandle: handle,
      l10n: l10n,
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
      icon: Icon(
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
  final AppLocalizations l10n;

  const _TextEditorWindowContent({
    required this.windowHandle,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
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
        ),
        icons: const AdwTextEditorIcons(
          backIcon: Icon(AdwIcons.go_previous_symbolic, size: 16),
          openIcon: Icon(AdwIcons.document_open_symbolic, size: 16),
          newTabIcon: AdwTabNewIcon(size: 16),
          saveIcon: Icon(AdwIcons.document_save_symbolic, size: 16),
          searchIcon: Icon(AdwIcons.edit_find_symbolic, size: 16),
          menuIcon: Icon(AdwIcons.open_menu_symbolic, size: 16),
          closeIcon: Icon(AdwIcons.window_close_symbolic, size: 16),
          replaceIcon: Icon(AdwIcons.edit_find_replace_symbolic, size: 16),
          previousMatchIcon: Icon(AdwIcons.go_up_symbolic, size: 16),
          nextMatchIcon: Icon(AdwIcons.go_down_symbolic, size: 16),
          zoomInIcon: Icon(AdwIcons.zoom_in_symbolic, size: 16),
          zoomOutIcon: Icon(AdwIcons.zoom_out_symbolic, size: 16),
          sidebarIcon: AdwSidebarIcon(size: 16),
          checkIcon: Icon(AdwIcons.object_select_symbolic, size: 16),
        ),
      ),
    );
  }
}
