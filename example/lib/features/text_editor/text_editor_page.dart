import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

/// Thin demo wrapper around [AdwTextEditorView] injecting `adwaitter_icons`.
class TextEditorPage extends StatelessWidget {
  final AdwTextEditorController? controller;

  const TextEditorPage({super.key, this.controller});

  @override
  Widget build(BuildContext context) {
    return AdwTextEditorView(
      controller: controller,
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
          openIcon: Icon(AdwIcons.document_open_symbolic, size: 16),
          newTabIcon: Icon(AdwIcons.tab_new_symbolic, size: 16),
          saveIcon: Icon(AdwIcons.document_save_symbolic, size: 16),
          searchIcon: Icon(AdwIcons.edit_find_symbolic, size: 16),
          menuIcon: Icon(AdwIcons.open_menu_symbolic, size: 16),
          closeIcon: Icon(AdwIcons.window_close_symbolic, size: 16),
          replaceIcon: Icon(AdwIcons.edit_find_replace_symbolic, size: 16),
          previousMatchIcon: Icon(AdwIcons.go_up_symbolic, size: 16),
          nextMatchIcon: Icon(AdwIcons.go_down_symbolic, size: 16),
          zoomInIcon: Icon(AdwIcons.zoom_in_symbolic, size: 16),
          zoomOutIcon: Icon(AdwIcons.zoom_out_symbolic, size: 16),
          sidebarIcon: Icon(AdwIcons.sidebar_show_symbolic, size: 16),
          checkIcon: Icon(AdwIcons.object_select_symbolic, size: 16),
        ),
      ),
    );
  }
}
