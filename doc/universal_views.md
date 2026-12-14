# Universal Views

`libadwaitter` includes **6 pre-built, ready-to-use GNOME views** composed
atomically from `adwaitter` primitives. Each view exposes its own controller,
inherited `Scope`, customizable `Config`, swappable `Backend` (local I/O on
desktop/mobile and in-memory fallback on Web), and reusable sub-widgets.

While every view works out of the box, you are never locked into a monolithic
screen: you can replace individual sub-widgets or build completely new custom
views from scratch using the underlying `adwaitter` atoms (`AdwTerminalView`,
`AdwSourceView`, `AdwItemView`, `AdwPathBar`, `AdwZoomView`, `AdwMarkdownView`,
`AdwWaveform`, etc.).

## Included Views

- **`AdwConsoleView`** *(GNOME Console)* — Tabbed terminal emulator built on
  `AdwTerminalView` and `AdwPty`.
- **`AdwFileView`** *(GNOME Files / Nautilus)* — File manager with sidebar,
  `AdwPathBar`, `AdwItemView` (list/grid/columns), tabs, search, and
  `AdwStorage` volume discovery.
- **`AdwTextEditorView`** *(GNOME Text Editor)* — Multi-tab source/text editor
  built on `AdwSourceView` with find & replace and status bar.
- **`AdwImageViewer`** *(GNOME Loupe)* — Interactive image viewer built on
  `AdwZoomView` with floating OSD controls and properties sidebar.
- **`AdwMediaPlayerSheet`** & **`AdwNowPlayingView`** *(GNOME Music / Amberol)*
  — Adaptive mini-player bar and expandable `AdwBottomSheet` / now-playing view
  with `AdwWaveform`, queue panel, and `AdwMediaSession` integration.
- **`AdwDocumentView`** *(GNOME Papers / Evince)* — Document reader built on
  `AdwZoomView` and `AdwMarkdownView` with thumbnail/outline sidebar and search.

All 6 views can be tested live in the `example/` app (**Adwaitter Demo**).
