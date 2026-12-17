import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// All pages showcased in the Adwaitter Demo application.
enum DemoPage {
  welcome,
  navigationView,
  splitViews,
  viewSwitcher,
  tabView,
  bottomSheet,
  carousel,
  boxedLists,
  toggleGroups,
  buttons,
  banner,
  toasts,
  spinner,
  progressBar,
  avatar,
  alertDialog,
  aboutDialog,
  clamp,
  wrapBox,
  multiLayoutView,
  styleClasses,
  animations,
  notifications,
  mediaPlayer,
  systemTray,
  dragDrop,
  files,
  console,
  textEditor,
  imageViewer,
  documentView,
  polkit,
  appearance,
}

extension DemoPageMeta on DemoPage {
  String get title {
    switch (this) {
      case DemoPage.welcome:
        return 'Welcome';
      case DemoPage.navigationView:
        return 'Navigation View';
      case DemoPage.splitViews:
        return 'Split Views';
      case DemoPage.viewSwitcher:
        return 'View Switcher';
      case DemoPage.tabView:
        return 'Tab View';
      case DemoPage.bottomSheet:
        return 'Bottom Sheet';
      case DemoPage.carousel:
        return 'Carousel';
      case DemoPage.boxedLists:
        return 'Boxed Lists';
      case DemoPage.toggleGroups:
        return 'Toggle Groups';
      case DemoPage.buttons:
        return 'Buttons';
      case DemoPage.banner:
        return 'Banner';
      case DemoPage.toasts:
        return 'Toasts';
      case DemoPage.spinner:
        return 'Spinner';
      case DemoPage.progressBar:
        return 'Progress Bar';
      case DemoPage.avatar:
        return 'Avatar';
      case DemoPage.alertDialog:
        return 'Alert Dialog';
      case DemoPage.aboutDialog:
        return 'About Dialog';
      case DemoPage.clamp:
        return 'Clamp';
      case DemoPage.wrapBox:
        return 'Wrap Box';
      case DemoPage.multiLayoutView:
        return 'Multi-Layout View';
      case DemoPage.styleClasses:
        return 'Style Classes';
      case DemoPage.animations:
        return 'Animations';
      case DemoPage.notifications:
        return 'Notifications';
      case DemoPage.mediaPlayer:
        return 'Media Player';
      case DemoPage.systemTray:
        return 'System Tray';
      case DemoPage.dragDrop:
        return 'Drag & Drop';
      case DemoPage.files:
        return 'Files';
      case DemoPage.console:
        return 'Console';
      case DemoPage.textEditor:
        return 'Text Editor';
      case DemoPage.imageViewer:
        return 'Image Viewer';
      case DemoPage.documentView:
        return 'Document Viewer';
      case DemoPage.polkit:
        return (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows)
            ? 'Administrator (UAC)'
            : 'Polkit (Superuser)';
      case DemoPage.appearance:
        return 'Appearance & Accent';
    }
  }
}

