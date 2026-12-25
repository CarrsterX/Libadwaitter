import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';

import '../demo_icons.dart';
import '../l10n/generated/app_localizations.dart';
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
    if (icon != null) return AdwIcon(icon!, size: size);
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

List<DemoCatalogSection> buildDemoCatalogSections(AppLocalizations l10n) => [
      DemoCatalogSection(
        entries: [
          DemoCatalogEntry(
            page: DemoPage.welcome,
            title: l10n.pageWelcome,
            iconWidget: const AdwaitterSymbolicLogo(size: 16),
          ),
        ],
      ),
      DemoCatalogSection(
        title: l10n.sectionNavigation,
        entries: [
          DemoCatalogEntry(
            page: DemoPage.navigationView,
            title: l10n.pageNavigationView,
            iconWidget:
                const DemoWidgetIcon(DemoIconType.navigationView, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.splitViews,
            title: l10n.pageSplitViews,
            iconWidget: const DemoWidgetIcon(DemoIconType.splitView, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.viewSwitcher,
            title: l10n.pageViewSwitcher,
            iconWidget:
                const DemoWidgetIcon(DemoIconType.viewSwitcher, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.tabView,
            title: l10n.pageTabView,
            iconWidget: const DemoWidgetIcon(DemoIconType.tabView, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.bottomSheet,
            title: l10n.pageBottomSheet,
            iconWidget:
                const DemoWidgetIcon(DemoIconType.bottomSheet, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.carousel,
            title: l10n.pageCarousel,
            iconWidget: const DemoWidgetIcon(DemoIconType.carousel, size: 16),
          ),
        ],
      ),
      DemoCatalogSection(
        title: l10n.sectionControls,
        entries: [
          DemoCatalogEntry(
            page: DemoPage.boxedLists,
            title: l10n.pageBoxedLists,
            iconWidget: const DemoWidgetIcon(DemoIconType.boxedList, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.toggleGroups,
            title: l10n.pageToggleGroups,
            iconWidget:
                const DemoWidgetIcon(DemoIconType.toggleGroup, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.buttons,
            title: l10n.pageButtons,
            iconWidget: const DemoWidgetIcon(DemoIconType.buttons, size: 16),
          ),
        ],
      ),
      DemoCatalogSection(
        title: l10n.sectionDisplay,
        entries: [
          DemoCatalogEntry(
            page: DemoPage.banner,
            title: l10n.pageBanner,
            iconWidget: const DemoWidgetIcon(DemoIconType.banner, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.toasts,
            title: l10n.pageToasts,
            iconWidget: const DemoWidgetIcon(DemoIconType.toasts, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.spinner,
            title: l10n.pageSpinner,
            iconWidget: const DemoWidgetIcon(DemoIconType.spinner, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.progressBar,
            title: l10n.pageProgressBar,
            icon: AdwIcons.content_loading_symbolic,
          ),
          DemoCatalogEntry(
            page: DemoPage.avatar,
            title: l10n.pageAvatar,
            iconWidget: const DemoWidgetIcon(DemoIconType.avatar, size: 16),
          ),
        ],
      ),
      DemoCatalogSection(
        title: l10n.sectionDialogs,
        entries: [
          DemoCatalogEntry(
            page: DemoPage.alertDialog,
            title: l10n.pageAlertDialog,
            iconWidget:
                const DemoWidgetIcon(DemoIconType.alertDialog, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.aboutDialog,
            title: l10n.pageAboutDialog,
            iconWidget:
                const DemoWidgetIcon(DemoIconType.aboutDialog, size: 16),
          ),
        ],
      ),
      DemoCatalogSection(
        title: l10n.sectionLayout,
        entries: [
          DemoCatalogEntry(
            page: DemoPage.clamp,
            title: l10n.pageClamp,
            iconWidget: const DemoWidgetIcon(DemoIconType.clamp, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.wrapBox,
            title: l10n.pageWrapBox,
            iconWidget: const DemoWidgetIcon(DemoIconType.wrapBox, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.multiLayoutView,
            title: l10n.pageMultiLayoutView,
            iconWidget:
                const DemoWidgetIcon(DemoIconType.multiLayoutView, size: 16),
          ),
        ],
      ),
      DemoCatalogSection(
        title: l10n.sectionMiscellaneous,
        entries: [
          DemoCatalogEntry(
            page: DemoPage.styleClasses,
            title: l10n.pageStyleClasses,
            iconWidget:
                const DemoWidgetIcon(DemoIconType.styleClasses, size: 16),
          ),
          DemoCatalogEntry(
            page: DemoPage.animations,
            title: l10n.pageAnimations,
            iconWidget: const DemoWidgetIcon(DemoIconType.animations, size: 16),
          ),
        ],
      ),
      DemoCatalogSection(
        title: l10n.sectionSystem,
        entries: [
          DemoCatalogEntry(
            page: DemoPage.notifications,
            title: l10n.pageNotifications,
            icon: AdwIcons.preferences_system_notifications_symbolic,
          ),
          DemoCatalogEntry(
            page: DemoPage.mediaPlayer,
            title: l10n.pageMediaPlayer,
            icon: AdwIcons.audio_x_generic_symbolic,
          ),
          DemoCatalogEntry(
            page: DemoPage.systemTray,
            title: l10n.pageSystemTray,
            icon: AdwIcons.applications_system_symbolic,
            isVisible: _isDesktopLinuxOrWindows,
          ),
          DemoCatalogEntry(
            page: DemoPage.dragDrop,
            title: l10n.pageDragDrop,
            icon: AdwIcons.folder_download_symbolic,
          ),
          DemoCatalogEntry(
            page: DemoPage.files,
            title: l10n.pageFiles,
            icon: AdwIcons.folder_symbolic,
          ),
          DemoCatalogEntry(
            page: DemoPage.console,
            title: l10n.pageConsole,
            icon: AdwIcons.utilities_terminal_symbolic,
          ),
          DemoCatalogEntry(
            page: DemoPage.textEditor,
            title: l10n.pageTextEditor,
            icon: AdwIcons.accessories_text_editor_symbolic,
          ),
          DemoCatalogEntry(
            page: DemoPage.imageViewer,
            title: l10n.pageImageViewer,
            icon: AdwIcons.image_x_generic_symbolic,
          ),
          DemoCatalogEntry(
            page: DemoPage.documentView,
            title: l10n.pageDocumentViewer,
            icon: AdwIcons.help_contents_symbolic,
          ),
          DemoCatalogEntry(
            page: DemoPage.polkit,
            title: !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
                ? l10n.pageAdminUac
                : l10n.pagePolkit,
            icon: AdwIcons.security_high_symbolic,
            isVisible: _isDesktopLinuxOrWindows,
          ),
        ],
      ),
    ];

bool hasDemoCatalogResults(List<DemoCatalogSection> sections, String filter) =>
    sections.any((s) => s.visibleEntries(filter).isNotEmpty);
