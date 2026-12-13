import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';

import '../demo_icons.dart';
import 'adwaitter_logo.dart';
import 'demo_page.dart';

class DemoCatalogEntry {
  final DemoPage page;
  final String title;
  final Widget? iconWidget;
  final IconData? icon;
  final bool Function()? isVisible;

  const DemoCatalogEntry({
    required this.page,
    required this.title,
    this.iconWidget,
    this.icon,
    this.isVisible,
  });

  bool get visible => isVisible == null || isVisible!();

  Widget? resolveIcon({double? size}) {
    if (iconWidget != null) return iconWidget;
    if (icon != null) return Icon(icon, size: size);
    return null;
  }
}

class DemoCatalogSection {
  final String? title;
  final List<DemoCatalogEntry> entries;

  const DemoCatalogSection({
    this.title,
    required this.entries,
  });

  List<DemoCatalogEntry> visibleEntries([String filter = '']) {
    final normalized = filter.trim().toLowerCase();
    return entries.where((entry) {
      if (!entry.visible) return false;
      if (normalized.isEmpty) return true;
      return entry.title.toLowerCase().contains(normalized);
    }).toList(growable: false);
  }
}

bool _isDesktopLinuxOrWindows() =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows);

final List<DemoCatalogSection> demoCatalogSections = [
  const DemoCatalogSection(
    entries: [
      DemoCatalogEntry(
        page: DemoPage.welcome,
        title: 'Welcome',
        iconWidget: AdwaitterSymbolicLogo(size: 16),
      ),
    ],
  ),
  const DemoCatalogSection(
    title: 'Navigation',
    entries: [
      DemoCatalogEntry(
        page: DemoPage.navigationView,
        title: 'Navigation View',
        iconWidget: DemoWidgetIcon(DemoIconType.navigationView, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.splitViews,
        title: 'Split Views',
        iconWidget: DemoWidgetIcon(DemoIconType.splitView, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.viewSwitcher,
        title: 'View Switcher',
        iconWidget: DemoWidgetIcon(DemoIconType.viewSwitcher, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.tabView,
        title: 'Tab View',
        iconWidget: DemoWidgetIcon(DemoIconType.tabView, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.bottomSheet,
        title: 'Bottom Sheet',
        iconWidget: DemoWidgetIcon(DemoIconType.bottomSheet, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.carousel,
        title: 'Carousel',
        iconWidget: DemoWidgetIcon(DemoIconType.carousel, size: 16),
      ),
    ],
  ),
  const DemoCatalogSection(
    title: 'Controls',
    entries: [
      DemoCatalogEntry(
        page: DemoPage.boxedLists,
        title: 'Boxed Lists',
        iconWidget: DemoWidgetIcon(DemoIconType.boxedList, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.toggleGroups,
        title: 'Toggle Groups',
        iconWidget: DemoWidgetIcon(DemoIconType.toggleGroup, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.buttons,
        title: 'Buttons',
        iconWidget: DemoWidgetIcon(DemoIconType.buttons, size: 16),
      ),
    ],
  ),
  const DemoCatalogSection(
    title: 'Display',
    entries: [
      DemoCatalogEntry(
        page: DemoPage.banner,
        title: 'Banner',
        iconWidget: DemoWidgetIcon(DemoIconType.banner, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.toasts,
        title: 'Toasts',
        iconWidget: DemoWidgetIcon(DemoIconType.toasts, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.spinner,
        title: 'Spinner',
        iconWidget: DemoWidgetIcon(DemoIconType.spinner, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.avatar,
        title: 'Avatar',
        iconWidget: DemoWidgetIcon(DemoIconType.avatar, size: 16),
      ),
    ],
  ),
  const DemoCatalogSection(
    title: 'Dialogs',
    entries: [
      DemoCatalogEntry(
        page: DemoPage.alertDialog,
        title: 'Alert Dialog',
        iconWidget: DemoWidgetIcon(DemoIconType.alertDialog, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.aboutDialog,
        title: 'About Dialog',
        iconWidget: DemoWidgetIcon(DemoIconType.aboutDialog, size: 16),
      ),
    ],
  ),
  const DemoCatalogSection(
    title: 'Layout',
    entries: [
      DemoCatalogEntry(
        page: DemoPage.clamp,
        title: 'Clamp',
        iconWidget: DemoWidgetIcon(DemoIconType.clamp, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.wrapBox,
        title: 'Wrap Box',
        iconWidget: DemoWidgetIcon(DemoIconType.wrapBox, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.multiLayoutView,
        title: 'Multi-Layout View',
        iconWidget: DemoWidgetIcon(DemoIconType.multiLayoutView, size: 16),
      ),
    ],
  ),
  const DemoCatalogSection(
    title: 'Miscellaneous',
    entries: [
      DemoCatalogEntry(
        page: DemoPage.styleClasses,
        title: 'Style Classes',
        iconWidget: DemoWidgetIcon(DemoIconType.styleClasses, size: 16),
      ),
      DemoCatalogEntry(
        page: DemoPage.animations,
        title: 'Animations',
        iconWidget: DemoWidgetIcon(DemoIconType.animations, size: 16),
      ),
    ],
  ),
  DemoCatalogSection(
    title: 'System',
    entries: [
      const DemoCatalogEntry(
        page: DemoPage.notifications,
        title: 'Notifications',
        icon: AdwIcons.preferences_system_notifications_symbolic,
      ),
      const DemoCatalogEntry(
        page: DemoPage.mediaPlayer,
        title: 'Media Player',
        icon: AdwIcons.audio_x_generic_symbolic,
      ),
      DemoCatalogEntry(
        page: DemoPage.systemTray,
        title: 'System Tray',
        icon: AdwIcons.applications_system_symbolic,
        isVisible: _isDesktopLinuxOrWindows,
      ),
      const DemoCatalogEntry(
        page: DemoPage.dragDrop,
        title: 'Drag & Drop',
        icon: AdwIcons.folder_download_symbolic,
      ),
      const DemoCatalogEntry(
        page: DemoPage.files,
        title: 'Files',
        icon: AdwIcons.folder_symbolic,
      ),
      const DemoCatalogEntry(
        page: DemoPage.console,
        title: 'Console',
        icon: AdwIcons.utilities_terminal_symbolic,
      ),
      const DemoCatalogEntry(
        page: DemoPage.textEditor,
        title: 'Text Editor',
        icon: AdwIcons.accessories_text_editor_symbolic,
      ),
      const DemoCatalogEntry(
        page: DemoPage.imageViewer,
        title: 'Image Viewer',
        icon: AdwIcons.image_x_generic_symbolic,
      ),
      const DemoCatalogEntry(
        page: DemoPage.documentView,
        title: 'Document Viewer',
        icon: AdwIcons.help_contents_symbolic,
      ),
      DemoCatalogEntry(
        page: DemoPage.polkit,
        title: !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
            ? 'Administrator (UAC)'
            : 'Polkit (Superuser)',
        icon: AdwIcons.security_high_symbolic,
        isVisible: _isDesktopLinuxOrWindows,
      ),
    ],
  ),
];

bool hasDemoCatalogResults(String filter) =>
    demoCatalogSections.any((s) => s.visibleEntries(filter).isNotEmpty);
