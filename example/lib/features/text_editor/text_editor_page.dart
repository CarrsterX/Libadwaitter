import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

/// Opens a GNOME Text Editor window on desktop OSes (Linux/Windows/macOS)
/// or pushes a full-screen Text Editor route on mobile/Web.
AdwSubWindowHandle openTextEditorDemoWindow() {
  return AdwSubWindowManager.instance.openWindow(
    size: const Size(860, 620),
    title: 'Text Editor',
    delegateSafeAreaToChild: true,
    builder: (context, handle) =>
        _TextEditorWindowContent(windowHandle: handle),
  );
}

/// Launcher page for the GNOME Text Editor demo.
class TextEditorPage extends StatelessWidget {
  const TextEditorPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    return AdwStatusPage(
      icon: Icon(
        AdwIcons.accessories_text_editor_symbolic,
        size: 128,
        color: theme.colors.statusIconColor,
      ),
      title: const Text('Text Editor'),
      description: const Text(
        'GNOME Text Editor with multi-tab editing, line numbers, and find & replace',
      ),
      child: Center(
        child: AdwButton.pill(
          onPressed: openTextEditorDemoWindow,
          child: const Text('Open Text Editor'),
        ),
      ),
    );
  }
}

class _TextEditorWindowContent extends StatelessWidget {
  final AdwSubWindowHandle windowHandle;

  const _TextEditorWindowContent({required this.windowHandle});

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
      config: const AdwTextEditorConfig(
        icons: AdwTextEditorIcons(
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
