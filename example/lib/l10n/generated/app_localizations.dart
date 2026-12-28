import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es')
  ];

  /// Application title shown in the OS task switcher and header bar.
  ///
  /// In en, this message translates to:
  /// **'Adwaitter Demo'**
  String get appTitle;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Adwaitter Demo'**
  String get welcomeTitle;

  /// No description provided for @welcomeDescription.
  ///
  /// In en, this message translates to:
  /// **'This is a tour of the features the library has to offer'**
  String get welcomeDescription;

  /// No description provided for @menuInspector.
  ///
  /// In en, this message translates to:
  /// **'Inspector'**
  String get menuInspector;

  /// No description provided for @menuInspectorToast.
  ///
  /// In en, this message translates to:
  /// **'Resize or use Flutter DevTools to inspect'**
  String get menuInspectorToast;

  /// No description provided for @menuAdaptivePreview.
  ///
  /// In en, this message translates to:
  /// **'Adaptive Preview'**
  String get menuAdaptivePreview;

  /// No description provided for @menuAdaptivePreviewToast.
  ///
  /// In en, this message translates to:
  /// **'Resize the window to preview adaptive layouts'**
  String get menuAdaptivePreviewToast;

  /// No description provided for @menuTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get menuTheme;

  /// No description provided for @menuPreferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get menuPreferences;

  /// No description provided for @menuKeyboardShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard Shortcuts'**
  String get menuKeyboardShortcuts;

  /// No description provided for @menuAboutApp.
  ///
  /// In en, this message translates to:
  /// **'About Adwaitter Demo'**
  String get menuAboutApp;

  /// No description provided for @searchFindPages.
  ///
  /// In en, this message translates to:
  /// **'Find pages'**
  String get searchFindPages;

  /// No description provided for @searchNoResultsTitle.
  ///
  /// In en, this message translates to:
  /// **'No Results Found'**
  String get searchNoResultsTitle;

  /// No description provided for @searchNoResultsDescription.
  ///
  /// In en, this message translates to:
  /// **'Try a different search'**
  String get searchNoResultsDescription;

  /// No description provided for @sectionNavigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get sectionNavigation;

  /// No description provided for @sectionControls.
  ///
  /// In en, this message translates to:
  /// **'Controls'**
  String get sectionControls;

  /// No description provided for @sectionDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get sectionDisplay;

  /// No description provided for @sectionDialogs.
  ///
  /// In en, this message translates to:
  /// **'Dialogs'**
  String get sectionDialogs;

  /// No description provided for @sectionLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get sectionLayout;

  /// No description provided for @sectionMiscellaneous.
  ///
  /// In en, this message translates to:
  /// **'Miscellaneous'**
  String get sectionMiscellaneous;

  /// No description provided for @sectionSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get sectionSystem;

  /// No description provided for @pageWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get pageWelcome;

  /// No description provided for @pageNavigationView.
  ///
  /// In en, this message translates to:
  /// **'Navigation View'**
  String get pageNavigationView;

  /// No description provided for @pageSplitViews.
  ///
  /// In en, this message translates to:
  /// **'Split Views'**
  String get pageSplitViews;

  /// No description provided for @pageViewSwitcher.
  ///
  /// In en, this message translates to:
  /// **'View Switcher'**
  String get pageViewSwitcher;

  /// No description provided for @pageTabView.
  ///
  /// In en, this message translates to:
  /// **'Tab View'**
  String get pageTabView;

  /// No description provided for @pageBottomSheet.
  ///
  /// In en, this message translates to:
  /// **'Bottom Sheet'**
  String get pageBottomSheet;

  /// No description provided for @pageCarousel.
  ///
  /// In en, this message translates to:
  /// **'Carousel'**
  String get pageCarousel;

  /// No description provided for @pageBoxedLists.
  ///
  /// In en, this message translates to:
  /// **'Boxed Lists'**
  String get pageBoxedLists;

  /// No description provided for @pageToggleGroups.
  ///
  /// In en, this message translates to:
  /// **'Toggle Groups'**
  String get pageToggleGroups;

  /// No description provided for @pageButtons.
  ///
  /// In en, this message translates to:
  /// **'Buttons'**
  String get pageButtons;

  /// No description provided for @pageBanner.
  ///
  /// In en, this message translates to:
  /// **'Banner'**
  String get pageBanner;

  /// No description provided for @pageToasts.
  ///
  /// In en, this message translates to:
  /// **'Toasts'**
  String get pageToasts;

  /// No description provided for @pageSpinner.
  ///
  /// In en, this message translates to:
  /// **'Spinner'**
  String get pageSpinner;

  /// No description provided for @pageAvatar.
  ///
  /// In en, this message translates to:
  /// **'Avatar'**
  String get pageAvatar;

  /// No description provided for @pageAlertDialog.
  ///
  /// In en, this message translates to:
  /// **'Alert Dialog'**
  String get pageAlertDialog;

  /// No description provided for @pageAboutDialog.
  ///
  /// In en, this message translates to:
  /// **'About Dialog'**
  String get pageAboutDialog;

  /// No description provided for @pageClamp.
  ///
  /// In en, this message translates to:
  /// **'Clamp'**
  String get pageClamp;

  /// No description provided for @pageWrapBox.
  ///
  /// In en, this message translates to:
  /// **'Wrap Box'**
  String get pageWrapBox;

  /// No description provided for @pageMultiLayoutView.
  ///
  /// In en, this message translates to:
  /// **'Multi-Layout View'**
  String get pageMultiLayoutView;

  /// No description provided for @pageStyleClasses.
  ///
  /// In en, this message translates to:
  /// **'Style Classes'**
  String get pageStyleClasses;

  /// No description provided for @pageAnimations.
  ///
  /// In en, this message translates to:
  /// **'Animations'**
  String get pageAnimations;

  /// No description provided for @pageNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get pageNotifications;

  /// No description provided for @pageMediaPlayer.
  ///
  /// In en, this message translates to:
  /// **'Media Player'**
  String get pageMediaPlayer;

  /// No description provided for @pageSystemTray.
  ///
  /// In en, this message translates to:
  /// **'System Tray'**
  String get pageSystemTray;

  /// No description provided for @pageDragDrop.
  ///
  /// In en, this message translates to:
  /// **'Drag & Drop'**
  String get pageDragDrop;

  /// No description provided for @pageFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get pageFiles;

  /// No description provided for @pageConsole.
  ///
  /// In en, this message translates to:
  /// **'Console'**
  String get pageConsole;

  /// No description provided for @pageTextEditor.
  ///
  /// In en, this message translates to:
  /// **'Text Editor'**
  String get pageTextEditor;

  /// No description provided for @pageImageViewer.
  ///
  /// In en, this message translates to:
  /// **'Image Viewer'**
  String get pageImageViewer;

  /// No description provided for @pageDocumentViewer.
  ///
  /// In en, this message translates to:
  /// **'Document Viewer'**
  String get pageDocumentViewer;

  /// No description provided for @pageAdminUac.
  ///
  /// In en, this message translates to:
  /// **'Administrator (UAC)'**
  String get pageAdminUac;

  /// No description provided for @pagePolkit.
  ///
  /// In en, this message translates to:
  /// **'Polkit (Superuser)'**
  String get pagePolkit;

  /// No description provided for @shortcutsSectionGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get shortcutsSectionGeneral;

  /// No description provided for @shortcutsOpenMenu.
  ///
  /// In en, this message translates to:
  /// **'Open Menu'**
  String get shortcutsOpenMenu;

  /// No description provided for @shortcutsPreferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get shortcutsPreferences;

  /// No description provided for @shortcutsKeyboardShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard Shortcuts'**
  String get shortcutsKeyboardShortcuts;

  /// No description provided for @shortcutsCloseWindow.
  ///
  /// In en, this message translates to:
  /// **'Close Current Window'**
  String get shortcutsCloseWindow;

  /// No description provided for @shortcutsQuit.
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get shortcutsQuit;

  /// No description provided for @shortcutsSectionTabView.
  ///
  /// In en, this message translates to:
  /// **'Tab View'**
  String get shortcutsSectionTabView;

  /// No description provided for @shortcutsNewTab.
  ///
  /// In en, this message translates to:
  /// **'New Tab'**
  String get shortcutsNewTab;

  /// No description provided for @shortcutsNewWindow.
  ///
  /// In en, this message translates to:
  /// **'New Window'**
  String get shortcutsNewWindow;

  /// No description provided for @shortcutsCloseTab.
  ///
  /// In en, this message translates to:
  /// **'Close Tab'**
  String get shortcutsCloseTab;

  /// No description provided for @shortcutsPreviousTab.
  ///
  /// In en, this message translates to:
  /// **'Previous Tab'**
  String get shortcutsPreviousTab;

  /// No description provided for @shortcutsNextTab.
  ///
  /// In en, this message translates to:
  /// **'Next Tab'**
  String get shortcutsNextTab;

  /// No description provided for @shortcutsFirstTab.
  ///
  /// In en, this message translates to:
  /// **'First Tab'**
  String get shortcutsFirstTab;

  /// No description provided for @shortcutsLastTab.
  ///
  /// In en, this message translates to:
  /// **'Last Tab'**
  String get shortcutsLastTab;

  /// No description provided for @shortcutsMoveTabLeft.
  ///
  /// In en, this message translates to:
  /// **'Move Tab Left'**
  String get shortcutsMoveTabLeft;

  /// No description provided for @shortcutsMoveTabRight.
  ///
  /// In en, this message translates to:
  /// **'Move Tab Right'**
  String get shortcutsMoveTabRight;

  /// No description provided for @shortcutsSwitchTab1to9.
  ///
  /// In en, this message translates to:
  /// **'Switch to Tab 1–9'**
  String get shortcutsSwitchTab1to9;

  /// No description provided for @shortcutsSwitchTab10.
  ///
  /// In en, this message translates to:
  /// **'Switch to Tab 10'**
  String get shortcutsSwitchTab10;

  /// No description provided for @aboutComments.
  ///
  /// In en, this message translates to:
  /// **'Tour of the features in Adwaitter.'**
  String get aboutComments;

  /// No description provided for @aboutSpecialThanks.
  ///
  /// In en, this message translates to:
  /// **'Special thanks to'**
  String get aboutSpecialThanks;

  /// No description provided for @aboutInspiredBy.
  ///
  /// In en, this message translates to:
  /// **'Inspired by'**
  String get aboutInspiredBy;

  /// No description provided for @aboutFlutterSummary.
  ///
  /// In en, this message translates to:
  /// **'Build apps for any screen'**
  String get aboutFlutterSummary;

  /// No description provided for @aboutLibadwaitaSummary.
  ///
  /// In en, this message translates to:
  /// **'Building blocks for modern GNOME apps'**
  String get aboutLibadwaitaSummary;

  /// No description provided for @prefsPageLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get prefsPageLayout;

  /// No description provided for @prefsPageLayoutDesc.
  ///
  /// In en, this message translates to:
  /// **'Preferences pages can have a description'**
  String get prefsPageLayoutDesc;

  /// No description provided for @prefsPageLayoutBanner.
  ///
  /// In en, this message translates to:
  /// **'Preferences pages can have a banner'**
  String get prefsPageLayoutBanner;

  /// No description provided for @prefsGroupPages.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get prefsGroupPages;

  /// No description provided for @prefsGroupPagesDesc.
  ///
  /// In en, this message translates to:
  /// **'Preferences are organized in pages, this example has the following pages:'**
  String get prefsGroupPagesDesc;

  /// No description provided for @prefsPageSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get prefsPageSearch;

  /// No description provided for @prefsGroupGroups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get prefsGroupGroups;

  /// No description provided for @prefsGroupGroupsDesc.
  ///
  /// In en, this message translates to:
  /// **'Preferences are grouped together, a group can have a title and a description. Descriptions will be wrapped if they are too long. This page has the following groups:'**
  String get prefsGroupGroupsDesc;

  /// No description provided for @prefsUntitledGroup.
  ///
  /// In en, this message translates to:
  /// **'An Untitled Group'**
  String get prefsUntitledGroup;

  /// No description provided for @prefsGroupPreferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get prefsGroupPreferences;

  /// No description provided for @prefsRowAppended.
  ///
  /// In en, this message translates to:
  /// **'Preferences rows are appended to the list box'**
  String get prefsRowAppended;

  /// No description provided for @prefsOtherWidgets.
  ///
  /// In en, this message translates to:
  /// **'Other widgets are appended after the list box'**
  String get prefsOtherWidgets;

  /// No description provided for @prefsGroupToasts.
  ///
  /// In en, this message translates to:
  /// **'Toasts'**
  String get prefsGroupToasts;

  /// No description provided for @prefsShowToast.
  ///
  /// In en, this message translates to:
  /// **'Show a Toast'**
  String get prefsShowToast;

  /// No description provided for @prefsExampleToast.
  ///
  /// In en, this message translates to:
  /// **'Example Toast'**
  String get prefsExampleToast;

  /// No description provided for @prefsShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get prefsShow;

  /// No description provided for @prefsGroupSubpages.
  ///
  /// In en, this message translates to:
  /// **'Subpages'**
  String get prefsGroupSubpages;

  /// No description provided for @prefsGroupSubpagesDesc.
  ///
  /// In en, this message translates to:
  /// **'Preferences dialogs can have subpages'**
  String get prefsGroupSubpagesDesc;

  /// No description provided for @prefsOpenSubpage.
  ///
  /// In en, this message translates to:
  /// **'Open Subpage'**
  String get prefsOpenSubpage;

  /// No description provided for @prefsOpenAnotherSubpage.
  ///
  /// In en, this message translates to:
  /// **'Open Another Subpage'**
  String get prefsOpenAnotherSubpage;

  /// No description provided for @prefsGroupSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching'**
  String get prefsGroupSearching;

  /// No description provided for @prefsGroupSearchingDesc.
  ///
  /// In en, this message translates to:
  /// **'Preferences can be searched, do so using one of the following ways:'**
  String get prefsGroupSearchingDesc;

  /// No description provided for @prefsSearchActivateButton.
  ///
  /// In en, this message translates to:
  /// **'Activate the Search Button'**
  String get prefsSearchActivateButton;

  /// No description provided for @prefsSearchTypeDirectly.
  ///
  /// In en, this message translates to:
  /// **'Directly Type Your Search'**
  String get prefsSearchTypeDirectly;

  /// No description provided for @prefsSubpageTitle.
  ///
  /// In en, this message translates to:
  /// **'Subpage'**
  String get prefsSubpageTitle;

  /// No description provided for @prefsThisIsSubpage.
  ///
  /// In en, this message translates to:
  /// **'This Is a Subpage'**
  String get prefsThisIsSubpage;

  /// No description provided for @prefsAnotherSubpageTitle.
  ///
  /// In en, this message translates to:
  /// **'Another Subpage'**
  String get prefsAnotherSubpageTitle;

  /// No description provided for @prefsThisIsAnotherSubpage.
  ///
  /// In en, this message translates to:
  /// **'This Is Another Subpage'**
  String get prefsThisIsAnotherSubpage;

  /// No description provided for @colorSchemeTitle.
  ///
  /// In en, this message translates to:
  /// **'Color Scheme'**
  String get colorSchemeTitle;

  /// No description provided for @themeModeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeModeSystem;

  /// No description provided for @themeModeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeModeLight;

  /// No description provided for @themeModeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeModeDark;

  /// No description provided for @accentColorTitle.
  ///
  /// In en, this message translates to:
  /// **'Accent Color'**
  String get accentColorTitle;

  /// No description provided for @accentColorDescWeb.
  ///
  /// In en, this message translates to:
  /// **'Choose a highlight color for the application.'**
  String get accentColorDescWeb;

  /// No description provided for @accentColorDescNative.
  ///
  /// In en, this message translates to:
  /// **'Choose a highlight color or use the adaptive system accent color.'**
  String get accentColorDescNative;

  /// No description provided for @adaptiveSystemColor.
  ///
  /// In en, this message translates to:
  /// **'Adaptive System Color'**
  String get adaptiveSystemColor;

  /// No description provided for @adaptiveSystemColorDesc.
  ///
  /// In en, this message translates to:
  /// **'Automatically follows your system accent color'**
  String get adaptiveSystemColorDesc;

  /// No description provided for @accessibilityTitle.
  ///
  /// In en, this message translates to:
  /// **'Accessibility'**
  String get accessibilityTitle;

  /// No description provided for @switchStatusShapes.
  ///
  /// In en, this message translates to:
  /// **'Switch Status Shapes'**
  String get switchStatusShapes;

  /// No description provided for @switchStatusShapesDesc.
  ///
  /// In en, this message translates to:
  /// **'Show I/O state indicators inside toggle switches'**
  String get switchStatusShapesDesc;

  /// No description provided for @commonRunDemo.
  ///
  /// In en, this message translates to:
  /// **'Run the Demo'**
  String get commonRunDemo;

  /// No description provided for @navViewDesc.
  ///
  /// In en, this message translates to:
  /// **'A page-based navigation container'**
  String get navViewDesc;

  /// No description provided for @navViewPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Page {number}'**
  String navViewPageTitle(int number);

  /// No description provided for @navViewThisIsPage3.
  ///
  /// In en, this message translates to:
  /// **'This is Page 3'**
  String get navViewThisIsPage3;

  /// No description provided for @navViewOpenPage.
  ///
  /// In en, this message translates to:
  /// **'Open Page {number}'**
  String navViewOpenPage(int number);

  /// No description provided for @splitViewsDesc.
  ///
  /// In en, this message translates to:
  /// **'Widgets that display sidebar and content'**
  String get splitViewsDesc;

  /// No description provided for @splitViewNavigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation Split View'**
  String get splitViewNavigation;

  /// No description provided for @splitViewOverlay.
  ///
  /// In en, this message translates to:
  /// **'Overlay Split View'**
  String get splitViewOverlay;

  /// No description provided for @splitViewSidebar.
  ///
  /// In en, this message translates to:
  /// **'Sidebar'**
  String get splitViewSidebar;

  /// No description provided for @splitViewContent.
  ///
  /// In en, this message translates to:
  /// **'Content'**
  String get splitViewContent;

  /// No description provided for @splitViewOpenContent.
  ///
  /// In en, this message translates to:
  /// **'Open Content'**
  String get splitViewOpenContent;

  /// No description provided for @splitViewStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get splitViewStart;

  /// No description provided for @splitViewEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get splitViewEnd;

  /// No description provided for @viewSwitcherDesc.
  ///
  /// In en, this message translates to:
  /// **'Widgets to switch the window\'s view'**
  String get viewSwitcherDesc;

  /// No description provided for @viewSwitcherDemoTitle.
  ///
  /// In en, this message translates to:
  /// **'AdwViewSwitcher Demo'**
  String get viewSwitcherDemoTitle;

  /// No description provided for @viewSwitcherWorld.
  ///
  /// In en, this message translates to:
  /// **'World'**
  String get viewSwitcherWorld;

  /// No description provided for @viewSwitcherWorldDesc.
  ///
  /// In en, this message translates to:
  /// **'World clocks view'**
  String get viewSwitcherWorldDesc;

  /// No description provided for @viewSwitcherAlarm.
  ///
  /// In en, this message translates to:
  /// **'Alarm'**
  String get viewSwitcherAlarm;

  /// No description provided for @viewSwitcherAlarmDesc.
  ///
  /// In en, this message translates to:
  /// **'Alarms view'**
  String get viewSwitcherAlarmDesc;

  /// No description provided for @viewSwitcherStopwatch.
  ///
  /// In en, this message translates to:
  /// **'Stopwatch'**
  String get viewSwitcherStopwatch;

  /// No description provided for @viewSwitcherStopwatchDesc.
  ///
  /// In en, this message translates to:
  /// **'3 active laps'**
  String get viewSwitcherStopwatchDesc;

  /// No description provided for @viewSwitcherTimer.
  ///
  /// In en, this message translates to:
  /// **'Timer'**
  String get viewSwitcherTimer;

  /// No description provided for @viewSwitcherTimerDesc.
  ///
  /// In en, this message translates to:
  /// **'Timer needs attention'**
  String get viewSwitcherTimerDesc;

  /// No description provided for @tabViewDesc.
  ///
  /// In en, this message translates to:
  /// **'A modern tab widget'**
  String get tabViewDesc;

  /// No description provided for @bottomSheetDesc.
  ///
  /// In en, this message translates to:
  /// **'A bottom sheet with an optional bottom bar'**
  String get bottomSheetDesc;

  /// No description provided for @bottomSheetPullUp.
  ///
  /// In en, this message translates to:
  /// **'Pull Up Here'**
  String get bottomSheetPullUp;

  /// No description provided for @carouselDesc.
  ///
  /// In en, this message translates to:
  /// **'A widget for paginated scrolling'**
  String get carouselDesc;

  /// No description provided for @carouselAnotherPage.
  ///
  /// In en, this message translates to:
  /// **'Another Page'**
  String get carouselAnotherPage;

  /// No description provided for @carouselReturnFirst.
  ///
  /// In en, this message translates to:
  /// **'Return to the First Page'**
  String get carouselReturnFirst;

  /// No description provided for @carouselOrientation.
  ///
  /// In en, this message translates to:
  /// **'Orientation'**
  String get carouselOrientation;

  /// No description provided for @carouselHorizontal.
  ///
  /// In en, this message translates to:
  /// **'Horizontal'**
  String get carouselHorizontal;

  /// No description provided for @carouselVertical.
  ///
  /// In en, this message translates to:
  /// **'Vertical'**
  String get carouselVertical;

  /// No description provided for @carouselPageIndicators.
  ///
  /// In en, this message translates to:
  /// **'Page Indicators'**
  String get carouselPageIndicators;

  /// No description provided for @carouselDots.
  ///
  /// In en, this message translates to:
  /// **'Dots'**
  String get carouselDots;

  /// No description provided for @carouselLines.
  ///
  /// In en, this message translates to:
  /// **'Lines'**
  String get carouselLines;

  /// No description provided for @carouselScrollWheel.
  ///
  /// In en, this message translates to:
  /// **'Scroll Wheel'**
  String get carouselScrollWheel;

  /// No description provided for @carouselLongSwipes.
  ///
  /// In en, this message translates to:
  /// **'Long Swipes'**
  String get carouselLongSwipes;

  /// No description provided for @bannerDesc.
  ///
  /// In en, this message translates to:
  /// **'A bar with contextual information'**
  String get bannerDesc;

  /// No description provided for @bannerButtonActivated.
  ///
  /// In en, this message translates to:
  /// **'Banner button activated'**
  String get bannerButtonActivated;

  /// No description provided for @bannerShow.
  ///
  /// In en, this message translates to:
  /// **'Show Banner'**
  String get bannerShow;

  /// No description provided for @bannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get bannerTitle;

  /// No description provided for @bannerButton.
  ///
  /// In en, this message translates to:
  /// **'Button'**
  String get bannerButton;

  /// No description provided for @bannerSuggestedStyle.
  ///
  /// In en, this message translates to:
  /// **'Suggested Style'**
  String get bannerSuggestedStyle;

  /// No description provided for @toastsDesc.
  ///
  /// In en, this message translates to:
  /// **'Transient in-app notifications'**
  String get toastsDesc;

  /// No description provided for @toastsSimple.
  ///
  /// In en, this message translates to:
  /// **'Simple Toast'**
  String get toastsSimple;

  /// No description provided for @toastsWithAction.
  ///
  /// In en, this message translates to:
  /// **'Toast With an Action'**
  String get toastsWithAction;

  /// No description provided for @toastsUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get toastsUndo;

  /// No description provided for @toastsLongTitle.
  ///
  /// In en, this message translates to:
  /// **'Toast With a Long Title'**
  String get toastsLongTitle;

  /// No description provided for @spinnerDesc.
  ///
  /// In en, this message translates to:
  /// **'A modern spinner widget'**
  String get spinnerDesc;

  /// No description provided for @pageProgressBar.
  ///
  /// In en, this message translates to:
  /// **'Progress Bar'**
  String get pageProgressBar;

  /// No description provided for @progressBarDesc.
  ///
  /// In en, this message translates to:
  /// **'Linear progress indicator with determinate, indeterminate pulsing, and .osd styles.'**
  String get progressBarDesc;

  /// No description provided for @progressBarIndeterminateTitle.
  ///
  /// In en, this message translates to:
  /// **'Indeterminate Line Loading'**
  String get progressBarIndeterminateTitle;

  /// No description provided for @progressBarIndeterminateSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pulsing animation (value: null)'**
  String get progressBarIndeterminateSubtitle;

  /// No description provided for @progressBarIndeterminateMode.
  ///
  /// In en, this message translates to:
  /// **'Indeterminate Mode'**
  String get progressBarIndeterminateMode;

  /// No description provided for @progressBarDeterminateTitle.
  ///
  /// In en, this message translates to:
  /// **'Determinate Progress'**
  String get progressBarDeterminateTitle;

  /// No description provided for @progressBarOsdTitle.
  ///
  /// In en, this message translates to:
  /// **'OSD Bar in AdwToolbarView'**
  String get progressBarOsdTitle;

  /// No description provided for @progressBarOsdToggle.
  ///
  /// In en, this message translates to:
  /// **'Show .osd Loading'**
  String get progressBarOsdToggle;

  /// No description provided for @progressBarPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get progressBarPreviewTitle;

  /// No description provided for @progressBarLoadingContent.
  ///
  /// In en, this message translates to:
  /// **'Loading content…'**
  String get progressBarLoadingContent;

  /// No description provided for @alertDialogDesc.
  ///
  /// In en, this message translates to:
  /// **'Adaptive alert dialog'**
  String get alertDialogDesc;

  /// No description provided for @alertDialogResponse.
  ///
  /// In en, this message translates to:
  /// **'Dialog response: {response}'**
  String alertDialogResponse(String response);

  /// No description provided for @alertDialogHeading.
  ///
  /// In en, this message translates to:
  /// **'Save Changes?'**
  String get alertDialogHeading;

  /// No description provided for @alertDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Open document contains unsaved changes. Changes which are not saved will be permanently lost.'**
  String get alertDialogBody;

  /// No description provided for @alertDialogCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get alertDialogCancel;

  /// No description provided for @alertDialogDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get alertDialogDiscard;

  /// No description provided for @alertDialogSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get alertDialogSave;

  /// No description provided for @aboutDialogDesc.
  ///
  /// In en, this message translates to:
  /// **'An about dialog'**
  String get aboutDialogDesc;

  /// No description provided for @clampDesc.
  ///
  /// In en, this message translates to:
  /// **'This page is clamped to smoothly grow up to a maximum width'**
  String get clampDesc;

  /// No description provided for @clampMaxWidth.
  ///
  /// In en, this message translates to:
  /// **'Maximum Width'**
  String get clampMaxWidth;

  /// No description provided for @clampTighteningThreshold.
  ///
  /// In en, this message translates to:
  /// **'Tightening Threshold'**
  String get clampTighteningThreshold;

  /// No description provided for @clampUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get clampUnit;

  /// No description provided for @wrapBoxDesc.
  ///
  /// In en, this message translates to:
  /// **'A box-like widget that can wrap into multiple lines.'**
  String get wrapBoxDesc;

  /// No description provided for @multiLayoutDesc.
  ///
  /// In en, this message translates to:
  /// **'A widget for switching between different layouts'**
  String get multiLayoutDesc;

  /// No description provided for @buttonsOpenClicked.
  ///
  /// In en, this message translates to:
  /// **'Open clicked'**
  String get buttonsOpenClicked;

  /// No description provided for @buttonsDesc.
  ///
  /// In en, this message translates to:
  /// **'Button helper widgets'**
  String get buttonsDesc;

  /// No description provided for @buttonsOpenLabel.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get buttonsOpenLabel;

  /// No description provided for @toggleGroupsDesc.
  ///
  /// In en, this message translates to:
  /// **'A group of toggle buttons'**
  String get toggleGroupsDesc;

  /// No description provided for @boxedListsDesc.
  ///
  /// In en, this message translates to:
  /// **'Rows for the boxed list pattern'**
  String get boxedListsDesc;

  /// No description provided for @styleClassesDesc.
  ///
  /// In en, this message translates to:
  /// **'Various widget styles available for use'**
  String get styleClassesDesc;

  /// No description provided for @consoleDesc.
  ///
  /// In en, this message translates to:
  /// **'Multi-tab terminal view with native PTY, WSL, and inline Flutter graphics'**
  String get consoleDesc;

  /// No description provided for @consoleOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Console'**
  String get consoleOpen;

  /// No description provided for @textEditorDesc.
  ///
  /// In en, this message translates to:
  /// **'GNOME Text Editor with multi-tab editing, line numbers, and find & replace'**
  String get textEditorDesc;

  /// No description provided for @textEditorOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Text Editor'**
  String get textEditorOpen;

  /// No description provided for @imageViewerDesc.
  ///
  /// In en, this message translates to:
  /// **'GNOME Image Viewer with pinch/wheel zoom, rotation, OSD controls, and properties inspector'**
  String get imageViewerDesc;

  /// No description provided for @imageViewerOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Image Viewer'**
  String get imageViewerOpen;

  /// No description provided for @documentViewerDesc.
  ///
  /// In en, this message translates to:
  /// **'Universal AdwDocumentView (AdwMarkdownView + AdwDocumentSidebar + AdwDocumentSearchBar) integrated with AdwTheme'**
  String get documentViewerDesc;

  /// No description provided for @documentViewerOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Document Viewer'**
  String get documentViewerOpen;

  /// No description provided for @notificationsDesc.
  ///
  /// In en, this message translates to:
  /// **'Native desktop & mobile notifications via AdwPortal'**
  String get notificationsDesc;

  /// No description provided for @mediaPlayerDesc.
  ///
  /// In en, this message translates to:
  /// **'Native MPRIS2, SMTC, and MediaSession controls'**
  String get mediaPlayerDesc;

  /// No description provided for @systemTrayDesc.
  ///
  /// In en, this message translates to:
  /// **'Native desktop System Tray icon and context menu'**
  String get systemTrayDesc;

  /// No description provided for @dragDropDesc.
  ///
  /// In en, this message translates to:
  /// **'Native bidirectional Drag & Drop, Share, and Emoji Picker'**
  String get dragDropDesc;

  /// No description provided for @polkitDesc.
  ///
  /// In en, this message translates to:
  /// **'Privilege elevation via Polkit or Windows UAC'**
  String get polkitDesc;

  /// No description provided for @bannerDefaultTitle.
  ///
  /// In en, this message translates to:
  /// **'Metered connection — updates paused'**
  String get bannerDefaultTitle;

  /// No description provided for @bannerDefaultButton.
  ///
  /// In en, this message translates to:
  /// **'Network Settings'**
  String get bannerDefaultButton;

  /// No description provided for @buttonsItemLabel.
  ///
  /// In en, this message translates to:
  /// **'Item {number}'**
  String buttonsItemLabel(int number);

  /// No description provided for @buttonsItemSelected.
  ///
  /// In en, this message translates to:
  /// **'{item} selected'**
  String buttonsItemSelected(String item);

  /// No description provided for @toggleGroupWithLabels.
  ///
  /// In en, this message translates to:
  /// **'Group with Labels'**
  String get toggleGroupWithLabels;

  /// No description provided for @toggleGroupWithIcons.
  ///
  /// In en, this message translates to:
  /// **'Group with Icons'**
  String get toggleGroupWithIcons;

  /// No description provided for @toggleGroupGridView.
  ///
  /// In en, this message translates to:
  /// **'Grid View'**
  String get toggleGroupGridView;

  /// No description provided for @toggleGroupListView.
  ///
  /// In en, this message translates to:
  /// **'List View'**
  String get toggleGroupListView;

  /// No description provided for @toggleGroupDualView.
  ///
  /// In en, this message translates to:
  /// **'Dual View'**
  String get toggleGroupDualView;

  /// No description provided for @toggleGroupFlat.
  ///
  /// In en, this message translates to:
  /// **'Flat Group'**
  String get toggleGroupFlat;

  /// No description provided for @toggleGroupLeftAlign.
  ///
  /// In en, this message translates to:
  /// **'Left Align'**
  String get toggleGroupLeftAlign;

  /// No description provided for @toggleGroupCenterAlign.
  ///
  /// In en, this message translates to:
  /// **'Center Align'**
  String get toggleGroupCenterAlign;

  /// No description provided for @toggleGroupRightAlign.
  ///
  /// In en, this message translates to:
  /// **'Right Align'**
  String get toggleGroupRightAlign;

  /// No description provided for @toggleGroupJustify.
  ///
  /// In en, this message translates to:
  /// **'Justify'**
  String get toggleGroupJustify;

  /// No description provided for @toggleGroupRound.
  ///
  /// In en, this message translates to:
  /// **'Round Group'**
  String get toggleGroupRound;

  /// No description provided for @toggleGroupPictureMode.
  ///
  /// In en, this message translates to:
  /// **'Picture Mode'**
  String get toggleGroupPictureMode;

  /// No description provided for @toggleGroupRecordingMode.
  ///
  /// In en, this message translates to:
  /// **'Recording Mode'**
  String get toggleGroupRecordingMode;

  /// No description provided for @toggleGroup24Hour.
  ///
  /// In en, this message translates to:
  /// **'24-hour'**
  String get toggleGroup24Hour;

  /// No description provided for @toggleGroupAmPm.
  ///
  /// In en, this message translates to:
  /// **'AM / PM'**
  String get toggleGroupAmPm;

  /// No description provided for @aboutDialogReleaseNotes.
  ///
  /// In en, this message translates to:
  /// **'This release adds the following features:\n\n• Added a way to export fonts.\n• Better support for monospace fonts.\n• Added a way to preview italic text.\n• Bug fixes and performance improvements.\n• Translation updates.'**
  String get aboutDialogReleaseNotes;

  /// No description provided for @aboutDialogComments.
  ///
  /// In en, this message translates to:
  /// **'Typeset is an app that doesn’t exist and is used as an example content for this about dialog.'**
  String get aboutDialogComments;

  /// No description provided for @aboutDialogDocs.
  ///
  /// In en, this message translates to:
  /// **'Documentation'**
  String get aboutDialogDocs;

  /// No description provided for @aboutDialogFonts.
  ///
  /// In en, this message translates to:
  /// **'Fonts'**
  String get aboutDialogFonts;

  /// No description provided for @aboutDialogFontsLicense.
  ///
  /// In en, this message translates to:
  /// **'This application uses font data from <a href=\'https://example.org\'>somewhere</a>.'**
  String get aboutDialogFontsLicense;

  /// No description provided for @aboutDialogMyCat.
  ///
  /// In en, this message translates to:
  /// **'My cat'**
  String get aboutDialogMyCat;

  /// No description provided for @boxedRowSuffixTitle.
  ///
  /// In en, this message translates to:
  /// **'Rows Can Have Suffix Widgets'**
  String get boxedRowSuffixTitle;

  /// No description provided for @boxedRowAction.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get boxedRowAction;

  /// No description provided for @boxedRowActionClicked.
  ///
  /// In en, this message translates to:
  /// **'Action clicked'**
  String get boxedRowActionClicked;

  /// No description provided for @boxedRowPrefixTitle.
  ///
  /// In en, this message translates to:
  /// **'Rows Can Have Prefix Widgets'**
  String get boxedRowPrefixTitle;

  /// No description provided for @boxedEntryRows.
  ///
  /// In en, this message translates to:
  /// **'Entry Rows'**
  String get boxedEntryRows;

  /// No description provided for @boxedEntryRow.
  ///
  /// In en, this message translates to:
  /// **'Entry Row'**
  String get boxedEntryRow;

  /// No description provided for @boxedEntryConfirm.
  ///
  /// In en, this message translates to:
  /// **'Entry With Confirmation'**
  String get boxedEntryConfirm;

  /// No description provided for @boxedEntryApplied.
  ///
  /// In en, this message translates to:
  /// **'Applied: \"{value}\"'**
  String boxedEntryApplied(String value);

  /// No description provided for @boxedEntrySuffix.
  ///
  /// In en, this message translates to:
  /// **'Entry With Suffix'**
  String get boxedEntrySuffix;

  /// No description provided for @boxedEntrySuffixTriggered.
  ///
  /// In en, this message translates to:
  /// **'Suffix action triggered'**
  String get boxedEntrySuffixTriggered;

  /// No description provided for @boxedPasswordEntry.
  ///
  /// In en, this message translates to:
  /// **'Password Entry'**
  String get boxedPasswordEntry;

  /// No description provided for @boxedSpinRows.
  ///
  /// In en, this message translates to:
  /// **'Spin Rows'**
  String get boxedSpinRows;

  /// No description provided for @boxedSpinRow.
  ///
  /// In en, this message translates to:
  /// **'Spin Row'**
  String get boxedSpinRow;

  /// No description provided for @boxedSwitchRows.
  ///
  /// In en, this message translates to:
  /// **'Switch Rows'**
  String get boxedSwitchRows;

  /// No description provided for @boxedSwitchRow.
  ///
  /// In en, this message translates to:
  /// **'Switch Row'**
  String get boxedSwitchRow;

  /// No description provided for @boxedComboRows.
  ///
  /// In en, this message translates to:
  /// **'Combo Rows'**
  String get boxedComboRows;

  /// No description provided for @boxedComboRow.
  ///
  /// In en, this message translates to:
  /// **'Combo Row'**
  String get boxedComboRow;

  /// No description provided for @boxedEnumComboRow.
  ///
  /// In en, this message translates to:
  /// **'Enumeration Combo Row'**
  String get boxedEnumComboRow;

  /// No description provided for @boxedEnumComboSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This combo row was created from an enumeration'**
  String get boxedEnumComboSubtitle;

  /// No description provided for @boxedRowHaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Rows Have a Title'**
  String get boxedRowHaveTitle;

  /// No description provided for @boxedRowHaveSubtitle.
  ///
  /// In en, this message translates to:
  /// **'They also have a subtitle'**
  String get boxedRowHaveSubtitle;

  /// No description provided for @boxedExpanderRow.
  ///
  /// In en, this message translates to:
  /// **'Expander Row'**
  String get boxedExpanderRow;

  /// No description provided for @boxedNestedRow1.
  ///
  /// In en, this message translates to:
  /// **'A Nested Row'**
  String get boxedNestedRow1;

  /// No description provided for @boxedNestedRow2.
  ///
  /// In en, this message translates to:
  /// **'Another Nested Row'**
  String get boxedNestedRow2;

  /// No description provided for @boxedExpanderRowAction.
  ///
  /// In en, this message translates to:
  /// **'Expander Row With an Action'**
  String get boxedExpanderRowAction;

  /// No description provided for @boxedExpanderActionTriggered.
  ///
  /// In en, this message translates to:
  /// **'Expander action triggered'**
  String get boxedExpanderActionTriggered;

  /// No description provided for @boxedExpanderRowToggleable.
  ///
  /// In en, this message translates to:
  /// **'Toggleable Expander Row'**
  String get boxedExpanderRowToggleable;

  /// No description provided for @boxedPropertyRow.
  ///
  /// In en, this message translates to:
  /// **'Property Row'**
  String get boxedPropertyRow;

  /// No description provided for @boxedPropertyValue.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get boxedPropertyValue;

  /// No description provided for @boxedGroupsWithSuffix.
  ///
  /// In en, this message translates to:
  /// **'Groups With Suffix'**
  String get boxedGroupsWithSuffix;

  /// No description provided for @boxedGroupSuffixClicked.
  ///
  /// In en, this message translates to:
  /// **'Group suffix clicked'**
  String get boxedGroupSuffixClicked;

  /// No description provided for @boxedSuffixLabel.
  ///
  /// In en, this message translates to:
  /// **'Suffix'**
  String get boxedSuffixLabel;

  /// No description provided for @boxedGroupHeaderSuffix.
  ///
  /// In en, this message translates to:
  /// **'Groups Can Have a Header Suffix'**
  String get boxedGroupHeaderSuffix;

  /// No description provided for @boxedAddInputSource.
  ///
  /// In en, this message translates to:
  /// **'Add Input Source'**
  String get boxedAddInputSource;

  /// No description provided for @boxedAddCalendar.
  ///
  /// In en, this message translates to:
  /// **'Add Calendar'**
  String get boxedAddCalendar;

  /// No description provided for @boxedDeleteEvent.
  ///
  /// In en, this message translates to:
  /// **'Delete Event'**
  String get boxedDeleteEvent;

  /// No description provided for @boxedSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get boxedSearch;

  /// No description provided for @avatarSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A user avatar with generated fallback'**
  String get avatarSubtitle;

  /// No description provided for @avatarText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get avatarText;

  /// No description provided for @avatarShowInitials.
  ///
  /// In en, this message translates to:
  /// **'Show Initials'**
  String get avatarShowInitials;

  /// No description provided for @avatarFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get avatarFile;

  /// No description provided for @avatarNone.
  ///
  /// In en, this message translates to:
  /// **'(None)'**
  String get avatarNone;

  /// No description provided for @avatarSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get avatarSize;

  /// No description provided for @avatarExportToFile.
  ///
  /// In en, this message translates to:
  /// **'Export to File'**
  String get avatarExportToFile;

  /// No description provided for @animationsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Simple transitions'**
  String get animationsSubtitle;

  /// No description provided for @animationsTimed.
  ///
  /// In en, this message translates to:
  /// **'Timed'**
  String get animationsTimed;

  /// No description provided for @animationsSpring.
  ///
  /// In en, this message translates to:
  /// **'Spring'**
  String get animationsSpring;

  /// No description provided for @animationsEasing.
  ///
  /// In en, this message translates to:
  /// **'Easing'**
  String get animationsEasing;

  /// No description provided for @animationsDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get animationsDuration;

  /// No description provided for @animationsRepeatCount.
  ///
  /// In en, this message translates to:
  /// **'Repeat Count'**
  String get animationsRepeatCount;

  /// No description provided for @animationsReverse.
  ///
  /// In en, this message translates to:
  /// **'Reverse'**
  String get animationsReverse;

  /// No description provided for @animationsAlternate.
  ///
  /// In en, this message translates to:
  /// **'Alternate'**
  String get animationsAlternate;

  /// No description provided for @animationsInitialVelocity.
  ///
  /// In en, this message translates to:
  /// **'Initial Velocity'**
  String get animationsInitialVelocity;

  /// No description provided for @animationsDamping.
  ///
  /// In en, this message translates to:
  /// **'Damping'**
  String get animationsDamping;

  /// No description provided for @animationsMass.
  ///
  /// In en, this message translates to:
  /// **'Mass'**
  String get animationsMass;

  /// No description provided for @animationsStiffness.
  ///
  /// In en, this message translates to:
  /// **'Stiffness'**
  String get animationsStiffness;

  /// No description provided for @animationsEpsilon.
  ///
  /// In en, this message translates to:
  /// **'Epsilon'**
  String get animationsEpsilon;

  /// No description provided for @animationsClamp.
  ///
  /// In en, this message translates to:
  /// **'Clamp'**
  String get animationsClamp;

  /// No description provided for @polkitAuthUac.
  ///
  /// In en, this message translates to:
  /// **'UAC Authorization'**
  String get polkitAuthUac;

  /// No description provided for @polkitAuthPolkit.
  ///
  /// In en, this message translates to:
  /// **'Polkit Authorization'**
  String get polkitAuthPolkit;

  /// No description provided for @polkitAuthDescWin.
  ///
  /// In en, this message translates to:
  /// **'Checks token elevation or prompts with the Windows User Account Control dialog.'**
  String get polkitAuthDescWin;

  /// No description provided for @polkitAuthDescLinux.
  ///
  /// In en, this message translates to:
  /// **'Calls org.freedesktop.PolicyKit1.Authority.CheckAuthorization on the system D-Bus.'**
  String get polkitAuthDescLinux;

  /// No description provided for @polkitAdminAuth.
  ///
  /// In en, this message translates to:
  /// **'Administrator Authorization'**
  String get polkitAdminAuth;

  /// No description provided for @polkitCheck.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get polkitCheck;

  /// No description provided for @polkitPrompt.
  ///
  /// In en, this message translates to:
  /// **'Prompt'**
  String get polkitPrompt;

  /// No description provided for @polkitQuickTests.
  ///
  /// In en, this message translates to:
  /// **'Quick Tests (Unprivileged & Elevated)'**
  String get polkitQuickTests;

  /// No description provided for @polkitQuickTestsDescWin.
  ///
  /// In en, this message translates to:
  /// **'Safe read-only commands to verify both normal (CreateProcessW) and elevated (UAC) execution.'**
  String get polkitQuickTestsDescWin;

  /// No description provided for @polkitQuickTestsDescLinux.
  ///
  /// In en, this message translates to:
  /// **'Safe read-only commands to verify both normal (GSubprocess) and elevated (pkexec) execution.'**
  String get polkitQuickTestsDescLinux;

  /// No description provided for @polkitCurrentUser.
  ///
  /// In en, this message translates to:
  /// **'Current User (Normal)'**
  String get polkitCurrentUser;

  /// No description provided for @polkitWinVersion.
  ///
  /// In en, this message translates to:
  /// **'Windows Version (Normal)'**
  String get polkitWinVersion;

  /// No description provided for @polkitElevatedUac.
  ///
  /// In en, this message translates to:
  /// **'Elevated Privileges (UAC)'**
  String get polkitElevatedUac;

  /// No description provided for @polkitKernelInfo.
  ///
  /// In en, this message translates to:
  /// **'Kernel Info (Normal)'**
  String get polkitKernelInfo;

  /// No description provided for @polkitEffectiveUser.
  ///
  /// In en, this message translates to:
  /// **'Effective User (pkexec)'**
  String get polkitEffectiveUser;

  /// No description provided for @polkitRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get polkitRun;

  /// No description provided for @polkitRunAsAdmin.
  ///
  /// In en, this message translates to:
  /// **'Run as Admin'**
  String get polkitRunAsAdmin;

  /// No description provided for @polkitCustomCommand.
  ///
  /// In en, this message translates to:
  /// **'Custom Command'**
  String get polkitCustomCommand;

  /// No description provided for @polkitExecutable.
  ///
  /// In en, this message translates to:
  /// **'Executable'**
  String get polkitExecutable;

  /// No description provided for @polkitArguments.
  ///
  /// In en, this message translates to:
  /// **'Arguments (space-separated)'**
  String get polkitArguments;

  /// No description provided for @polkitExecute.
  ///
  /// In en, this message translates to:
  /// **'Execute'**
  String get polkitExecute;

  /// No description provided for @polkitNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get polkitNormal;

  /// No description provided for @polkitDetached.
  ///
  /// In en, this message translates to:
  /// **'Detached'**
  String get polkitDetached;

  /// No description provided for @polkitLastOutput.
  ///
  /// In en, this message translates to:
  /// **'Last Output'**
  String get polkitLastOutput;

  /// No description provided for @commonClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get commonClear;

  /// No description provided for @commonRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get commonRefresh;

  /// No description provided for @notifPermission.
  ///
  /// In en, this message translates to:
  /// **'Permission'**
  String get notifPermission;

  /// No description provided for @notifPermissionTitle.
  ///
  /// In en, this message translates to:
  /// **'Notification Permission'**
  String get notifPermissionTitle;

  /// No description provided for @notifStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status: {status}'**
  String notifStatusLabel(String status);

  /// No description provided for @notifStatusNotRequested.
  ///
  /// In en, this message translates to:
  /// **'Not requested'**
  String get notifStatusNotRequested;

  /// No description provided for @notifStatusGranted.
  ///
  /// In en, this message translates to:
  /// **'Granted'**
  String get notifStatusGranted;

  /// No description provided for @notifStatusDenied.
  ///
  /// In en, this message translates to:
  /// **'Denied'**
  String get notifStatusDenied;

  /// No description provided for @notifRequest.
  ///
  /// In en, this message translates to:
  /// **'Request'**
  String get notifRequest;

  /// No description provided for @notifCompose.
  ///
  /// In en, this message translates to:
  /// **'Compose'**
  String get notifCompose;

  /// No description provided for @notifTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get notifTitle;

  /// No description provided for @notifBody.
  ///
  /// In en, this message translates to:
  /// **'Body'**
  String get notifBody;

  /// No description provided for @notifPriority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get notifPriority;

  /// No description provided for @notifIncludeActions.
  ///
  /// In en, this message translates to:
  /// **'Include Action Buttons'**
  String get notifIncludeActions;

  /// No description provided for @notifIncludeActionsDesc.
  ///
  /// In en, this message translates to:
  /// **'Adds \"Open\" and \"Acknowledge\" buttons'**
  String get notifIncludeActionsDesc;

  /// No description provided for @notifSend.
  ///
  /// In en, this message translates to:
  /// **'Send Notification'**
  String get notifSend;

  /// No description provided for @notifWithdraw.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get notifWithdraw;

  /// No description provided for @notifReceivedEvents.
  ///
  /// In en, this message translates to:
  /// **'Received Events'**
  String get notifReceivedEvents;

  /// No description provided for @notifReceivedEventsDesc.
  ///
  /// In en, this message translates to:
  /// **'Click the notification body or one of its action buttons to verify native callbacks.'**
  String get notifReceivedEventsDesc;

  /// No description provided for @notifNoEvents.
  ///
  /// In en, this message translates to:
  /// **'No events received yet'**
  String get notifNoEvents;

  /// No description provided for @mediaExpandNowPlaying.
  ///
  /// In en, this message translates to:
  /// **'Expand Now Playing'**
  String get mediaExpandNowPlaying;

  /// No description provided for @mediaSystemBridge.
  ///
  /// In en, this message translates to:
  /// **'System Media Bridge'**
  String get mediaSystemBridge;

  /// No description provided for @mediaPlaybackStatus.
  ///
  /// In en, this message translates to:
  /// **'Playback Status'**
  String get mediaPlaybackStatus;

  /// No description provided for @mediaPlaying.
  ///
  /// In en, this message translates to:
  /// **'Playing'**
  String get mediaPlaying;

  /// No description provided for @mediaPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get mediaPaused;

  /// No description provided for @mediaStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get mediaStopped;

  /// No description provided for @mediaActiveTrack.
  ///
  /// In en, this message translates to:
  /// **'Active Track'**
  String get mediaActiveTrack;

  /// No description provided for @mediaNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get mediaNone;

  /// No description provided for @mediaLoopShuffle.
  ///
  /// In en, this message translates to:
  /// **'Loop / Shuffle'**
  String get mediaLoopShuffle;

  /// No description provided for @mediaReceivedCommands.
  ///
  /// In en, this message translates to:
  /// **'Received System Commands'**
  String get mediaReceivedCommands;

  /// No description provided for @mediaReceivedCommandsDesc.
  ///
  /// In en, this message translates to:
  /// **'Use GNOME Shell media controls, hardware keys, or Android media shade to control playback.'**
  String get mediaReceivedCommandsDesc;

  /// No description provided for @mediaNoCommands.
  ///
  /// In en, this message translates to:
  /// **'No system commands received yet'**
  String get mediaNoCommands;

  /// No description provided for @trayDetection.
  ///
  /// In en, this message translates to:
  /// **'Detection'**
  String get trayDetection;

  /// No description provided for @trayNotificationArea.
  ///
  /// In en, this message translates to:
  /// **'Notification Area'**
  String get trayNotificationArea;

  /// No description provided for @trayStatusNotifierHost.
  ///
  /// In en, this message translates to:
  /// **'StatusNotifier Host'**
  String get trayStatusNotifierHost;

  /// No description provided for @trayControls.
  ///
  /// In en, this message translates to:
  /// **'Background & Tray Controls'**
  String get trayControls;

  /// No description provided for @trayShowIcon.
  ///
  /// In en, this message translates to:
  /// **'Show Tray Icon'**
  String get trayShowIcon;

  /// No description provided for @trayHideOnClose.
  ///
  /// In en, this message translates to:
  /// **'Hide to Background on Close'**
  String get trayHideOnClose;

  /// No description provided for @trayHideOnCloseDesc.
  ///
  /// In en, this message translates to:
  /// **'Closing the window hides it to the tray instead of exiting'**
  String get trayHideOnCloseDesc;

  /// No description provided for @trayHideWindow.
  ///
  /// In en, this message translates to:
  /// **'Hide Window to Tray'**
  String get trayHideWindow;

  /// No description provided for @trayEvents.
  ///
  /// In en, this message translates to:
  /// **'Tray Events'**
  String get trayEvents;

  /// No description provided for @trayNoEvents.
  ///
  /// In en, this message translates to:
  /// **'No tray events received yet'**
  String get trayNoEvents;

  /// No description provided for @dndShareSheet.
  ///
  /// In en, this message translates to:
  /// **'Native Share Sheet'**
  String get dndShareSheet;

  /// No description provided for @dndShareSampleText.
  ///
  /// In en, this message translates to:
  /// **'Share Sample Text'**
  String get dndShareSampleText;

  /// No description provided for @dndShareSampleDesc.
  ///
  /// In en, this message translates to:
  /// **'Opens the native Share Sheet on Windows/Android or copies to clipboard on Linux'**
  String get dndShareSampleDesc;

  /// No description provided for @dndShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get dndShare;

  /// No description provided for @dndShareDroppedFiles.
  ///
  /// In en, this message translates to:
  /// **'Share Dropped Files'**
  String get dndShareDroppedFiles;

  /// No description provided for @dndShareDroppedEmpty.
  ///
  /// In en, this message translates to:
  /// **'Drop a file below first to enable sharing'**
  String get dndShareDroppedEmpty;

  /// No description provided for @dndShareFiles.
  ///
  /// In en, this message translates to:
  /// **'Share Files'**
  String get dndShareFiles;

  /// No description provided for @dndEmojiChooser.
  ///
  /// In en, this message translates to:
  /// **'Native Emoji Chooser'**
  String get dndEmojiChooser;

  /// No description provided for @dndDragOut.
  ///
  /// In en, this message translates to:
  /// **'Drag Out'**
  String get dndDragOut;

  /// No description provided for @dndDragOutDesc.
  ///
  /// In en, this message translates to:
  /// **'Grab the file below and drag it into your file manager, a text editor, or another app.'**
  String get dndDragOutDesc;

  /// No description provided for @filesDesc.
  ///
  /// In en, this message translates to:
  /// **'GNOME Files browser with tabs, path bar, grid/list views, and drag & drop'**
  String get filesDesc;

  /// No description provided for @filesOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Files'**
  String get filesOpen;

  /// No description provided for @docDocumentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get docDocumentsTitle;

  /// No description provided for @docOutlineTitle.
  ///
  /// In en, this message translates to:
  /// **'On This Page'**
  String get docOutlineTitle;

  /// No description provided for @docEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Document Open'**
  String get docEmptyTitle;

  /// No description provided for @docEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'Open a Markdown document or select one from the sidebar'**
  String get docEmptyDescription;

  /// No description provided for @docSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search in document…'**
  String get docSearchPlaceholder;

  /// No description provided for @docNoOutline.
  ///
  /// In en, this message translates to:
  /// **'No headings in this document'**
  String get docNoOutline;

  /// No description provided for @docOpenFileAction.
  ///
  /// In en, this message translates to:
  /// **'Open File…'**
  String get docOpenFileAction;

  /// No description provided for @docResetZoomAction.
  ///
  /// In en, this message translates to:
  /// **'Reset Zoom'**
  String get docResetZoomAction;

  /// No description provided for @docMatchesLabel.
  ///
  /// In en, this message translates to:
  /// **'matches'**
  String get docMatchesLabel;

  /// No description provided for @docSearchResultsTitle.
  ///
  /// In en, this message translates to:
  /// **'Search Results'**
  String get docSearchResultsTitle;

  /// No description provided for @docNoSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No results found'**
  String get docNoSearchResults;

  /// No description provided for @docSearchEmptyQuery.
  ///
  /// In en, this message translates to:
  /// **'Type to search'**
  String get docSearchEmptyQuery;

  /// No description provided for @docUnsupportedBinaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Unsupported File Format'**
  String get docUnsupportedBinaryTitle;

  /// No description provided for @docUnsupportedBinaryDescription.
  ///
  /// In en, this message translates to:
  /// **'This file is not a UTF-8 Markdown or plain text document.'**
  String get docUnsupportedBinaryDescription;

  /// No description provided for @docOpenExternalAction.
  ///
  /// In en, this message translates to:
  /// **'Open with System App'**
  String get docOpenExternalAction;

  /// No description provided for @docMarkdownOnlyMessage.
  ///
  /// In en, this message translates to:
  /// **'Only Markdown (.md) files are supported'**
  String get docMarkdownOnlyMessage;

  /// No description provided for @docContentsTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Contents'**
  String get docContentsTabLabel;

  /// No description provided for @docPagesTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get docPagesTabLabel;

  /// No description provided for @docNoPages.
  ///
  /// In en, this message translates to:
  /// **'No pages available'**
  String get docNoPages;

  /// No description provided for @docPageLabelPrefix.
  ///
  /// In en, this message translates to:
  /// **'Page'**
  String get docPageLabelPrefix;

  /// No description provided for @mpNoTrackPlaying.
  ///
  /// In en, this message translates to:
  /// **'No Track Playing'**
  String get mpNoTrackPlaying;

  /// No description provided for @mpEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Media Loaded'**
  String get mpEmptyTitle;

  /// No description provided for @mpEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'Add tracks to the queue to start playback'**
  String get mpEmptyDescription;

  /// No description provided for @mpQueueTitle.
  ///
  /// In en, this message translates to:
  /// **'Up Next'**
  String get mpQueueTitle;

  /// No description provided for @mpQueueEmpty.
  ///
  /// In en, this message translates to:
  /// **'Queue is empty'**
  String get mpQueueEmpty;

  /// No description provided for @filesSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search current folder…'**
  String get filesSearchPlaceholder;

  /// No description provided for @filesUntitledDoc.
  ///
  /// In en, this message translates to:
  /// **'Untitled Document'**
  String get filesUntitledDoc;

  /// No description provided for @filesEmptyFolderTitle.
  ///
  /// In en, this message translates to:
  /// **'Folder is Empty'**
  String get filesEmptyFolderTitle;

  /// No description provided for @filesEmptyFolderDesc.
  ///
  /// In en, this message translates to:
  /// **'There are no items in this folder'**
  String get filesEmptyFolderDesc;

  /// No description provided for @filesNewFolder.
  ///
  /// In en, this message translates to:
  /// **'New Folder…'**
  String get filesNewFolder;

  /// No description provided for @filesNewDocument.
  ///
  /// In en, this message translates to:
  /// **'New Document'**
  String get filesNewDocument;

  /// No description provided for @filesRename.
  ///
  /// In en, this message translates to:
  /// **'Rename…'**
  String get filesRename;

  /// No description provided for @filesDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get filesDelete;

  /// No description provided for @filesProperties.
  ///
  /// In en, this message translates to:
  /// **'Properties'**
  String get filesProperties;

  /// No description provided for @filesShowHidden.
  ///
  /// In en, this message translates to:
  /// **'Show Hidden Files'**
  String get filesShowHidden;

  /// No description provided for @filesCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get filesCreate;

  /// No description provided for @filesIconSize.
  ///
  /// In en, this message translates to:
  /// **'Icon Size'**
  String get filesIconSize;

  /// No description provided for @filesSort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get filesSort;

  /// No description provided for @filesOpenAction.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get filesOpenAction;

  /// No description provided for @filesOpenInNewTab.
  ///
  /// In en, this message translates to:
  /// **'Open in New Tab'**
  String get filesOpenInNewTab;

  /// No description provided for @filesExport.
  ///
  /// In en, this message translates to:
  /// **'Export…'**
  String get filesExport;

  /// No description provided for @filesShare.
  ///
  /// In en, this message translates to:
  /// **'Share…'**
  String get filesShare;

  /// No description provided for @filesSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select All'**
  String get filesSelectAll;

  /// No description provided for @filesCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get filesCopy;

  /// No description provided for @filesCut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get filesCut;

  /// No description provided for @filesPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get filesPaste;

  /// No description provided for @consoleCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get consoleCopy;

  /// No description provided for @consolePaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get consolePaste;

  /// No description provided for @consoleOpenInFiles.
  ///
  /// In en, this message translates to:
  /// **'Open in File Manager'**
  String get consoleOpenInFiles;

  /// No description provided for @editorOpen.
  ///
  /// In en, this message translates to:
  /// **'Open…'**
  String get editorOpen;

  /// No description provided for @editorFindReplace.
  ///
  /// In en, this message translates to:
  /// **'Find & Replace'**
  String get editorFindReplace;

  /// No description provided for @editorModified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get editorModified;

  /// No description provided for @imageRotateLeft.
  ///
  /// In en, this message translates to:
  /// **'Rotate Left'**
  String get imageRotateLeft;

  /// No description provided for @imageRotateRight.
  ///
  /// In en, this message translates to:
  /// **'Rotate Right'**
  String get imageRotateRight;

  /// No description provided for @tabViewDemoTitle.
  ///
  /// In en, this message translates to:
  /// **'Tab View Demo'**
  String get tabViewDemoTitle;

  /// No description provided for @tabViewTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Tab {number}'**
  String tabViewTabLabel(int number);

  /// No description provided for @tabViewMoveToNewWindow.
  ///
  /// In en, this message translates to:
  /// **'Move to New Window'**
  String get tabViewMoveToNewWindow;

  /// No description provided for @tabViewDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get tabViewDuplicate;

  /// No description provided for @tabViewPinTab.
  ///
  /// In en, this message translates to:
  /// **'Pin Tab'**
  String get tabViewPinTab;

  /// No description provided for @tabViewUnpinTab.
  ///
  /// In en, this message translates to:
  /// **'Unpin Tab'**
  String get tabViewUnpinTab;

  /// No description provided for @tabViewIcon.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get tabViewIcon;

  /// No description provided for @tabViewRefreshIcon.
  ///
  /// In en, this message translates to:
  /// **'Refresh Icon'**
  String get tabViewRefreshIcon;

  /// No description provided for @tabViewLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get tabViewLoading;

  /// No description provided for @tabViewNeedsAttention.
  ///
  /// In en, this message translates to:
  /// **'Needs Attention'**
  String get tabViewNeedsAttention;

  /// No description provided for @tabViewIndicator.
  ///
  /// In en, this message translates to:
  /// **'Indicator'**
  String get tabViewIndicator;

  /// No description provided for @tabViewCloseOtherTabs.
  ///
  /// In en, this message translates to:
  /// **'Close Other Tabs'**
  String get tabViewCloseOtherTabs;

  /// No description provided for @tabViewCloseLeft.
  ///
  /// In en, this message translates to:
  /// **'Close Tabs to the Left'**
  String get tabViewCloseLeft;

  /// No description provided for @tabViewCloseRight.
  ///
  /// In en, this message translates to:
  /// **'Close Tabs to the Right'**
  String get tabViewCloseRight;

  /// No description provided for @tabViewClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get tabViewClose;

  /// No description provided for @tabViewMuteTab.
  ///
  /// In en, this message translates to:
  /// **'Mute Tab'**
  String get tabViewMuteTab;

  /// No description provided for @tabViewUnmuteTab.
  ///
  /// In en, this message translates to:
  /// **'Unmute Tab'**
  String get tabViewUnmuteTab;

  /// No description provided for @tabViewCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 tab} other{{count} tabs}}'**
  String tabViewCount(int count);

  /// No description provided for @docViewDemoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Documentation & Markdown Showcase'**
  String get docViewDemoSubtitle;

  /// No description provided for @imageViewerOpenImage.
  ///
  /// In en, this message translates to:
  /// **'Open Image…'**
  String get imageViewerOpenImage;

  /// No description provided for @imageViewerZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom In'**
  String get imageViewerZoomIn;

  /// No description provided for @imageViewerZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom Out'**
  String get imageViewerZoomOut;

  /// No description provided for @imageViewerResetZoom.
  ///
  /// In en, this message translates to:
  /// **'Reset Zoom'**
  String get imageViewerResetZoom;

  /// No description provided for @imageViewerImageProperties.
  ///
  /// In en, this message translates to:
  /// **'Image Properties'**
  String get imageViewerImageProperties;

  /// No description provided for @imageViewerFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Fullscreen'**
  String get imageViewerFullscreen;

  /// No description provided for @imageViewerExitFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Exit Fullscreen'**
  String get imageViewerExitFullscreen;

  /// No description provided for @imageViewerNoImageSelected.
  ///
  /// In en, this message translates to:
  /// **'No image selected'**
  String get imageViewerNoImageSelected;

  /// No description provided for @imageViewerFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get imageViewerFolder;

  /// No description provided for @imageViewerName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get imageViewerName;

  /// No description provided for @imageViewerImageSize.
  ///
  /// In en, this message translates to:
  /// **'Image Size'**
  String get imageViewerImageSize;

  /// No description provided for @imageViewerImageFormat.
  ///
  /// In en, this message translates to:
  /// **'Image Format'**
  String get imageViewerImageFormat;

  /// No description provided for @imageViewerFileSize.
  ///
  /// In en, this message translates to:
  /// **'File Size'**
  String get imageViewerFileSize;

  /// No description provided for @imageViewerRotation.
  ///
  /// In en, this message translates to:
  /// **'Rotation'**
  String get imageViewerRotation;

  /// No description provided for @consoleClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get consoleClear;

  /// No description provided for @consoleTerminalOptionsMenu.
  ///
  /// In en, this message translates to:
  /// **'Terminal Options…'**
  String get consoleTerminalOptionsMenu;

  /// No description provided for @consoleTerminalOptionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Terminal Options'**
  String get consoleTerminalOptionsTitle;

  /// No description provided for @consoleAppearanceGroup.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get consoleAppearanceGroup;

  /// No description provided for @consoleTextSize.
  ///
  /// In en, this message translates to:
  /// **'Text Size (%)'**
  String get consoleTextSize;

  /// No description provided for @consoleShellEnvironmentGroup.
  ///
  /// In en, this message translates to:
  /// **'Shell & Environment'**
  String get consoleShellEnvironmentGroup;

  /// No description provided for @consoleEmulatedShell.
  ///
  /// In en, this message translates to:
  /// **'Emulated Shell'**
  String get consoleEmulatedShell;

  /// No description provided for @textEditorShowAllTabs.
  ///
  /// In en, this message translates to:
  /// **'Show All Tabs'**
  String get textEditorShowAllTabs;

  /// No description provided for @textEditorSaveAs.
  ///
  /// In en, this message translates to:
  /// **'Save As…'**
  String get textEditorSaveAs;

  /// No description provided for @textEditorDisplayLineNumbers.
  ///
  /// In en, this message translates to:
  /// **'Display Line Numbers'**
  String get textEditorDisplayLineNumbers;

  /// No description provided for @textEditorTextWrapping.
  ///
  /// In en, this message translates to:
  /// **'Text Wrapping'**
  String get textEditorTextWrapping;

  /// No description provided for @textEditorHighlightCurrentLine.
  ///
  /// In en, this message translates to:
  /// **'Highlight Current Line'**
  String get textEditorHighlightCurrentLine;

  /// No description provided for @textEditorDisplayRightMargin.
  ///
  /// In en, this message translates to:
  /// **'Display Right Margin'**
  String get textEditorDisplayRightMargin;

  /// No description provided for @textEditorFindPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get textEditorFindPlaceholder;

  /// No description provided for @textEditorReplacePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Replace with'**
  String get textEditorReplacePlaceholder;

  /// No description provided for @textEditorReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get textEditorReplace;

  /// No description provided for @textEditorReplaceAll.
  ///
  /// In en, this message translates to:
  /// **'Replace All'**
  String get textEditorReplaceAll;

  /// No description provided for @textEditorSaveChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Save Changes?'**
  String get textEditorSaveChangesTitle;

  /// No description provided for @textEditorCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get textEditorCancel;

  /// No description provided for @textEditorDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get textEditorDiscard;

  /// No description provided for @filesPlaces.
  ///
  /// In en, this message translates to:
  /// **'Places'**
  String get filesPlaces;

  /// No description provided for @filesTrash.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get filesTrash;

  /// No description provided for @filesRestoreFromTrash.
  ///
  /// In en, this message translates to:
  /// **'Restore from Trash'**
  String get filesRestoreFromTrash;

  /// No description provided for @filesEmptyTrash.
  ///
  /// In en, this message translates to:
  /// **'Empty Trash'**
  String get filesEmptyTrash;

  /// No description provided for @filesEmptyTrashTitle.
  ///
  /// In en, this message translates to:
  /// **'Empty Trash?'**
  String get filesEmptyTrashTitle;

  /// No description provided for @filesEmptyTrashBody.
  ///
  /// In en, this message translates to:
  /// **'All items in the Trash will be permanently deleted.'**
  String get filesEmptyTrashBody;

  /// No description provided for @filesInternalStorage.
  ///
  /// In en, this message translates to:
  /// **'Internal Storage'**
  String get filesInternalStorage;

  /// No description provided for @filesLimitedStorageBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Limited storage access — only folders are visible'**
  String get filesLimitedStorageBannerTitle;

  /// No description provided for @filesLimitedStorageBannerAction.
  ///
  /// In en, this message translates to:
  /// **'Grant Access'**
  String get filesLimitedStorageBannerAction;

  /// No description provided for @filesSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get filesSize;

  /// No description provided for @filesModified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get filesModified;

  /// No description provided for @filesNewFolderTitle.
  ///
  /// In en, this message translates to:
  /// **'New Folder'**
  String get filesNewFolderTitle;

  /// No description provided for @filesRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get filesRenameTitle;

  /// No description provided for @imageViewerViewImagesTitle.
  ///
  /// In en, this message translates to:
  /// **'View Images'**
  String get imageViewerViewImagesTitle;

  /// No description provided for @imageViewerViewImagesDesc.
  ///
  /// In en, this message translates to:
  /// **'Drag and drop images here or open files'**
  String get imageViewerViewImagesDesc;

  /// No description provided for @imageViewerOpenFiles.
  ///
  /// In en, this message translates to:
  /// **'Open Files…'**
  String get imageViewerOpenFiles;

  /// No description provided for @imageViewerUnableToDisplay.
  ///
  /// In en, this message translates to:
  /// **'Unable to Display Image'**
  String get imageViewerUnableToDisplay;

  /// No description provided for @imageViewerBestFit.
  ///
  /// In en, this message translates to:
  /// **'Best Fit'**
  String get imageViewerBestFit;

  /// No description provided for @filesUnableToOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Unable to Open Folder'**
  String get filesUnableToOpenFolder;

  /// No description provided for @filesRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get filesRetry;

  /// No description provided for @filesBrowseVirtualFolder.
  ///
  /// In en, this message translates to:
  /// **'Browse Virtual Folder'**
  String get filesBrowseVirtualFolder;

  /// No description provided for @filesFolderName.
  ///
  /// In en, this message translates to:
  /// **'Folder Name'**
  String get filesFolderName;

  /// No description provided for @filesType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get filesType;

  /// No description provided for @filesContents.
  ///
  /// In en, this message translates to:
  /// **'Contents'**
  String get filesContents;

  /// No description provided for @filesParentFolder.
  ///
  /// In en, this message translates to:
  /// **'Parent Folder'**
  String get filesParentFolder;

  /// No description provided for @filesNewTab.
  ///
  /// In en, this message translates to:
  /// **'New Tab'**
  String get filesNewTab;

  /// No description provided for @filesShowAllTabs.
  ///
  /// In en, this message translates to:
  /// **'Show All Tabs'**
  String get filesShowAllTabs;

  /// No description provided for @filesImportFiles.
  ///
  /// In en, this message translates to:
  /// **'Import Files…'**
  String get filesImportFiles;

  /// No description provided for @filesOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open Folder…'**
  String get filesOpenFolder;

  /// No description provided for @filesOpenWith.
  ///
  /// In en, this message translates to:
  /// **'Open With…'**
  String get filesOpenWith;

  /// No description provided for @filesSystemActions.
  ///
  /// In en, this message translates to:
  /// **'System Actions'**
  String get filesSystemActions;

  /// No description provided for @filesRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get filesRun;

  /// No description provided for @filesRunAsAdmin.
  ///
  /// In en, this message translates to:
  /// **'Run as Administrator'**
  String get filesRunAsAdmin;

  /// No description provided for @filesRunInTerminal.
  ///
  /// In en, this message translates to:
  /// **'Run in Terminal'**
  String get filesRunInTerminal;

  /// No description provided for @filesRunInTerminalAsAdmin.
  ///
  /// In en, this message translates to:
  /// **'Run in Terminal as Administrator'**
  String get filesRunInTerminalAsAdmin;

  /// No description provided for @filesOpenInTerminal.
  ///
  /// In en, this message translates to:
  /// **'Open in Terminal'**
  String get filesOpenInTerminal;

  /// No description provided for @filesShowInFileManager.
  ///
  /// In en, this message translates to:
  /// **'Show in File Manager'**
  String get filesShowInFileManager;

  /// No description provided for @filesLoadingActions.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get filesLoadingActions;

  /// No description provided for @filesNoAppsAvailable.
  ///
  /// In en, this message translates to:
  /// **'No applications found'**
  String get filesNoAppsAvailable;

  /// No description provided for @filesNoSystemActions.
  ///
  /// In en, this message translates to:
  /// **'No actions found'**
  String get filesNoSystemActions;

  /// No description provided for @filesReload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get filesReload;

  /// No description provided for @filesLastModified.
  ///
  /// In en, this message translates to:
  /// **'Last Modified'**
  String get filesLastModified;

  /// No description provided for @filesFirstModified.
  ///
  /// In en, this message translates to:
  /// **'First Modified'**
  String get filesFirstModified;

  /// No description provided for @imageViewerColorSpace.
  ///
  /// In en, this message translates to:
  /// **'Color Space'**
  String get imageViewerColorSpace;

  /// No description provided for @imageViewerSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get imageViewerSource;

  /// No description provided for @imageViewerDemoSample.
  ///
  /// In en, this message translates to:
  /// **'Built-in Demo Sample'**
  String get imageViewerDemoSample;

  /// No description provided for @aboutDialogRunDemo.
  ///
  /// In en, this message translates to:
  /// **'Run Demo'**
  String get aboutDialogRunDemo;

  /// No description provided for @aboutCopiedToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get aboutCopiedToClipboard;

  /// No description provided for @aboutDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get aboutDetails;

  /// No description provided for @aboutSupportQuestions.
  ///
  /// In en, this message translates to:
  /// **'Support Questions'**
  String get aboutSupportQuestions;

  /// No description provided for @aboutReportIssue.
  ///
  /// In en, this message translates to:
  /// **'Report an Issue'**
  String get aboutReportIssue;

  /// No description provided for @aboutCredits.
  ///
  /// In en, this message translates to:
  /// **'Credits'**
  String get aboutCredits;

  /// No description provided for @aboutLegal.
  ///
  /// In en, this message translates to:
  /// **'Legal'**
  String get aboutLegal;

  /// No description provided for @aboutAcknowledgements.
  ///
  /// In en, this message translates to:
  /// **'Acknowledgements'**
  String get aboutAcknowledgements;

  /// No description provided for @aboutOtherApps.
  ///
  /// In en, this message translates to:
  /// **'Other Apps'**
  String get aboutOtherApps;

  /// No description provided for @aboutWebsite.
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get aboutWebsite;

  /// No description provided for @aboutDevelopedBy.
  ///
  /// In en, this message translates to:
  /// **'Developed by'**
  String get aboutDevelopedBy;

  /// No description provided for @aboutArtworkBy.
  ///
  /// In en, this message translates to:
  /// **'Artwork by'**
  String get aboutArtworkBy;

  /// No description provided for @aboutTranslatedBy.
  ///
  /// In en, this message translates to:
  /// **'Translated by'**
  String get aboutTranslatedBy;

  /// No description provided for @prefsSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search preferences'**
  String get prefsSearchPlaceholder;

  /// No description provided for @shortcutsSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search shortcuts'**
  String get shortcutsSearchPlaceholder;

  /// No description provided for @aboutLegalNoWarrantyPrefix.
  ///
  /// In en, this message translates to:
  /// **'This application comes with absolutely no warranty. See the '**
  String get aboutLegalNoWarrantyPrefix;

  /// No description provided for @aboutLegalNoWarrantySuffix.
  ///
  /// In en, this message translates to:
  /// **' for details.'**
  String get aboutLegalNoWarrantySuffix;

  /// No description provided for @aboutWhatsNew.
  ///
  /// In en, this message translates to:
  /// **'What\'s New'**
  String get aboutWhatsNew;

  /// No description provided for @filesDevices.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get filesDevices;

  /// No description provided for @filesScanningDrives.
  ///
  /// In en, this message translates to:
  /// **'Scanning drives…'**
  String get filesScanningDrives;

  /// No description provided for @filesNoDrivesDetected.
  ///
  /// In en, this message translates to:
  /// **'No drives detected'**
  String get filesNoDrivesDetected;

  /// No description provided for @filesCreateShortcut.
  ///
  /// In en, this message translates to:
  /// **'Create Shortcut'**
  String get filesCreateShortcut;

  /// No description provided for @filesBatchRenameTitleFiles.
  ///
  /// In en, this message translates to:
  /// **'Rename {count} Files'**
  String filesBatchRenameTitleFiles(int count);

  /// No description provided for @filesBatchRenameTitleFolders.
  ///
  /// In en, this message translates to:
  /// **'Rename {count} Folders'**
  String filesBatchRenameTitleFolders(int count);

  /// No description provided for @filesBatchRenameTitleMixed.
  ///
  /// In en, this message translates to:
  /// **'Rename {count} Files and Folders'**
  String filesBatchRenameTitleMixed(int count);

  /// No description provided for @filesBatchRenameConfirm.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get filesBatchRenameConfirm;

  /// No description provided for @filesBatchRenameTemplateMode.
  ///
  /// In en, this message translates to:
  /// **'Rename using a template'**
  String get filesBatchRenameTemplateMode;

  /// No description provided for @filesBatchRenameReplaceMode.
  ///
  /// In en, this message translates to:
  /// **'Find and replace text'**
  String get filesBatchRenameReplaceMode;

  /// No description provided for @filesBatchRenameAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get filesBatchRenameAdd;

  /// No description provided for @filesBatchRenameOriginalNameToken.
  ///
  /// In en, this message translates to:
  /// **'Original file name'**
  String get filesBatchRenameOriginalNameToken;

  /// No description provided for @filesBatchRenameOriginalNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Original File Name'**
  String get filesBatchRenameOriginalNameLabel;

  /// No description provided for @filesBatchRenameAutoNumbers.
  ///
  /// In en, this message translates to:
  /// **'Automatic Numbers'**
  String get filesBatchRenameAutoNumbers;

  /// No description provided for @filesBatchRenameDate.
  ///
  /// In en, this message translates to:
  /// **'Date (YYYY-MM-DD)'**
  String get filesBatchRenameDate;

  /// No description provided for @filesBatchRenameExistingText.
  ///
  /// In en, this message translates to:
  /// **'Existing Text'**
  String get filesBatchRenameExistingText;

  /// No description provided for @filesBatchRenameReplaceWith.
  ///
  /// In en, this message translates to:
  /// **'Replace With'**
  String get filesBatchRenameReplaceWith;

  /// No description provided for @filesBatchRenameErrorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Names cannot be empty'**
  String get filesBatchRenameErrorEmpty;

  /// No description provided for @filesBatchRenameErrorSlashes.
  ///
  /// In en, this message translates to:
  /// **'Names cannot contain slashes'**
  String get filesBatchRenameErrorSlashes;

  /// No description provided for @filesBatchRenameErrorDuplicate.
  ///
  /// In en, this message translates to:
  /// **'“{name}” would not be a unique new name.'**
  String filesBatchRenameErrorDuplicate(Object name);

  /// No description provided for @filesBatchRenameErrorExists.
  ///
  /// In en, this message translates to:
  /// **'“{name}” already exists.'**
  String filesBatchRenameErrorExists(Object name);

  /// No description provided for @avatarInvalidImage.
  ///
  /// In en, this message translates to:
  /// **'Please select a valid image file'**
  String get avatarInvalidImage;

  /// No description provided for @avatarExportedTo.
  ///
  /// In en, this message translates to:
  /// **'Exported to {fileName}'**
  String avatarExportedTo(String fileName);

  /// No description provided for @toastsDeletedSingle.
  ///
  /// In en, this message translates to:
  /// **'‘Lorem Ipsum’ deleted'**
  String get toastsDeletedSingle;

  /// No description provided for @toastsDeletedMultiple.
  ///
  /// In en, this message translates to:
  /// **'{count} items deleted'**
  String toastsDeletedMultiple(int count);

  /// No description provided for @toastsUndoSingle.
  ///
  /// In en, this message translates to:
  /// **'Undoing deleting 1 item'**
  String get toastsUndoSingle;

  /// No description provided for @toastsUndoMultiple.
  ///
  /// In en, this message translates to:
  /// **'Undoing deleting {count} items'**
  String toastsUndoMultiple(int count);

  /// No description provided for @dndShareOpened.
  ///
  /// In en, this message translates to:
  /// **'Share sheet opened / copied'**
  String get dndShareOpened;

  /// No description provided for @dndShareFilesOpened.
  ///
  /// In en, this message translates to:
  /// **'File share opened'**
  String get dndShareFilesOpened;

  /// No description provided for @dndShareStatus.
  ///
  /// In en, this message translates to:
  /// **'Share {status}'**
  String dndShareStatus(String status);

  /// No description provided for @dndEmojiUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Native emoji chooser is available on Linux and Windows desktop'**
  String get dndEmojiUnsupported;

  /// No description provided for @notifSentToast.
  ///
  /// In en, this message translates to:
  /// **'System notification sent'**
  String get notifSentToast;

  /// No description provided for @notifErrorToast.
  ///
  /// In en, this message translates to:
  /// **'Notification {status}: {message}'**
  String notifErrorToast(String status, String message);

  /// No description provided for @notifWithdrawnToast.
  ///
  /// In en, this message translates to:
  /// **'Notification withdrawn'**
  String get notifWithdrawnToast;

  /// No description provided for @polkitDetachedToast.
  ///
  /// In en, this message translates to:
  /// **'Launched detached process'**
  String get polkitDetachedToast;

  /// No description provided for @polkitExitSuccessToast.
  ///
  /// In en, this message translates to:
  /// **'Completed successfully (exit 0)'**
  String get polkitExitSuccessToast;

  /// No description provided for @polkitExitCodeToast.
  ///
  /// In en, this message translates to:
  /// **'Exited with code {code}'**
  String polkitExitCodeToast(int code);

  /// No description provided for @filesToastOpened.
  ///
  /// In en, this message translates to:
  /// **'Opened “{name}”'**
  String filesToastOpened(String name);

  /// No description provided for @filesToastFolderNotFound.
  ///
  /// In en, this message translates to:
  /// **'Folder not found: {path}'**
  String filesToastFolderNotFound(String path);

  /// No description provided for @filesToastCreateDocFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create document: {error}'**
  String filesToastCreateDocFailed(String error);

  /// No description provided for @filesToastCreateFolderFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create folder: {error}'**
  String filesToastCreateFolderFailed(String error);

  /// No description provided for @filesToastRenamedSingle.
  ///
  /// In en, this message translates to:
  /// **'Renamed to “{name}”'**
  String filesToastRenamedSingle(String name);

  /// No description provided for @filesToastRenamedMultiple.
  ///
  /// In en, this message translates to:
  /// **'Renamed {count} items'**
  String filesToastRenamedMultiple(int count);

  /// No description provided for @filesToastRenamedPartial.
  ///
  /// In en, this message translates to:
  /// **'Renamed {renamed} of {total} items'**
  String filesToastRenamedPartial(int renamed, int total);

  /// No description provided for @filesToastRenameFailed.
  ///
  /// In en, this message translates to:
  /// **'Rename failed: {error}'**
  String filesToastRenameFailed(String error);

  /// No description provided for @filesToastDeletedSingle.
  ///
  /// In en, this message translates to:
  /// **'Deleted “{name}”'**
  String filesToastDeletedSingle(String name);

  /// No description provided for @filesToastDeletedMultiple.
  ///
  /// In en, this message translates to:
  /// **'Deleted {count} items'**
  String filesToastDeletedMultiple(int count);

  /// No description provided for @filesToastDeletedPartial.
  ///
  /// In en, this message translates to:
  /// **'Deleted {deleted} of {total} items'**
  String filesToastDeletedPartial(int deleted, int total);

  /// No description provided for @filesToastDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Delete failed: {error}'**
  String filesToastDeleteFailed(String error);

  /// No description provided for @filesToastMovedToTrashSingle.
  ///
  /// In en, this message translates to:
  /// **'Moved “{name}” to Trash'**
  String filesToastMovedToTrashSingle(String name);

  /// No description provided for @filesToastMovedToTrashMultiple.
  ///
  /// In en, this message translates to:
  /// **'Moved {count} items to Trash'**
  String filesToastMovedToTrashMultiple(int count);

  /// No description provided for @filesToastRestoredSingle.
  ///
  /// In en, this message translates to:
  /// **'Restored “{name}”'**
  String filesToastRestoredSingle(String name);

  /// No description provided for @filesToastRestoredMultiple.
  ///
  /// In en, this message translates to:
  /// **'Restored {count} items'**
  String filesToastRestoredMultiple(int count);

  /// No description provided for @filesToastRestoredPartial.
  ///
  /// In en, this message translates to:
  /// **'Restored {restored} of {total} items'**
  String filesToastRestoredPartial(int restored, int total);

  /// No description provided for @filesToastRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to restore “{name}”: {error}'**
  String filesToastRestoreFailed(String name, String error);

  /// No description provided for @filesToastUnableToRestoreSingle.
  ///
  /// In en, this message translates to:
  /// **'Unable to restore “{name}”'**
  String filesToastUnableToRestoreSingle(String name);

  /// No description provided for @filesToastUnableToRestoreMultiple.
  ///
  /// In en, this message translates to:
  /// **'Unable to restore selected items'**
  String get filesToastUnableToRestoreMultiple;

  /// No description provided for @filesToastTrashEmptied.
  ///
  /// In en, this message translates to:
  /// **'Trash emptied'**
  String get filesToastTrashEmptied;

  /// No description provided for @filesToastEmptyTrashFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to empty Trash: {error}'**
  String filesToastEmptyTrashFailed(String error);

  /// No description provided for @filesToastImported.
  ///
  /// In en, this message translates to:
  /// **'Imported {count} items'**
  String filesToastImported(int count);

  /// No description provided for @filesToastImportedSingle.
  ///
  /// In en, this message translates to:
  /// **'Imported 1 item'**
  String get filesToastImportedSingle;

  /// No description provided for @filesToastImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String filesToastImportFailed(String error);

  /// No description provided for @filesToastExported.
  ///
  /// In en, this message translates to:
  /// **'Exported “{name}”'**
  String filesToastExported(String name);

  /// No description provided for @filesToastExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {error}'**
  String filesToastExportFailed(String error);

  /// No description provided for @filesToastPasteFailed.
  ///
  /// In en, this message translates to:
  /// **'Paste failed: {error}'**
  String filesToastPasteFailed(String error);

  /// No description provided for @filesToastMovedSingle.
  ///
  /// In en, this message translates to:
  /// **'Moved 1 item to {destination}'**
  String filesToastMovedSingle(String destination);

  /// No description provided for @filesToastMovedMultiple.
  ///
  /// In en, this message translates to:
  /// **'Moved {count} items to {destination}'**
  String filesToastMovedMultiple(int count, String destination);

  /// No description provided for @filesToastAlreadyInFolder.
  ///
  /// In en, this message translates to:
  /// **'Already in this folder'**
  String get filesToastAlreadyInFolder;

  /// No description provided for @filesToastSavedDroppedText.
  ///
  /// In en, this message translates to:
  /// **'Saved dropped text as {fileName}'**
  String filesToastSavedDroppedText(String fileName);

  /// No description provided for @filesToastMoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Move failed: {error}'**
  String filesToastMoveFailed(String error);

  /// No description provided for @filesToastMountFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not mount {name}'**
  String filesToastMountFailed(String name);

  /// No description provided for @filesToastNoMountPoint.
  ///
  /// In en, this message translates to:
  /// **'{name} has no mount point'**
  String filesToastNoMountPoint(String name);

  /// No description provided for @filesToastUnmountFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not unmount {name}'**
  String filesToastUnmountFailed(String name);

  /// No description provided for @filesToastUnmounted.
  ///
  /// In en, this message translates to:
  /// **'Unmounted {name}'**
  String filesToastUnmounted(String name);

  /// No description provided for @filesToastEjectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not eject {name}'**
  String filesToastEjectFailed(String name);

  /// No description provided for @filesToastEjected.
  ///
  /// In en, this message translates to:
  /// **'Ejected {name}'**
  String filesToastEjected(String name);

  /// No description provided for @filesErrorFolderSlashes.
  ///
  /// In en, this message translates to:
  /// **'Folder names cannot contain slashes'**
  String get filesErrorFolderSlashes;

  /// No description provided for @filesErrorNameSlashes.
  ///
  /// In en, this message translates to:
  /// **'Name cannot contain slashes'**
  String get filesErrorNameSlashes;

  /// No description provided for @filesErrorItemExists.
  ///
  /// In en, this message translates to:
  /// **'A folder or file with this name already exists'**
  String get filesErrorItemExists;

  /// No description provided for @filesDeleteTitleSingle.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}”?'**
  String filesDeleteTitleSingle(String name);

  /// No description provided for @filesDeleteTitleMultiple.
  ///
  /// In en, this message translates to:
  /// **'Delete {count} items?'**
  String filesDeleteTitleMultiple(int count);

  /// No description provided for @filesDeleteBodyFile.
  ///
  /// In en, this message translates to:
  /// **'This file will be permanently deleted.'**
  String get filesDeleteBodyFile;

  /// No description provided for @filesDeleteBodyFolder.
  ///
  /// In en, this message translates to:
  /// **'This folder and all of its contents will be permanently deleted.'**
  String get filesDeleteBodyFolder;

  /// No description provided for @filesDeleteBodyMultiple.
  ///
  /// In en, this message translates to:
  /// **'These {count} items will be permanently deleted.'**
  String filesDeleteBodyMultiple(int count);

  /// No description provided for @filesTypeFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get filesTypeFolder;

  /// No description provided for @filesTypeFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get filesTypeFile;

  /// No description provided for @filesUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get filesUnknown;

  /// No description provided for @filesItemCountSingle.
  ///
  /// In en, this message translates to:
  /// **'1 item'**
  String get filesItemCountSingle;

  /// No description provided for @filesItemCountMultiple.
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String filesItemCountMultiple(int count);

  /// No description provided for @filesStatusSelectedFolder.
  ///
  /// In en, this message translates to:
  /// **'“{name}” selected'**
  String filesStatusSelectedFolder(String name);

  /// No description provided for @filesStatusSelectedFile.
  ///
  /// In en, this message translates to:
  /// **'“{name}” selected ({size})'**
  String filesStatusSelectedFile(String name, String size);

  /// No description provided for @filesStatusSelectedFolders.
  ///
  /// In en, this message translates to:
  /// **'{count} folders selected'**
  String filesStatusSelectedFolders(int count);

  /// No description provided for @filesStatusSelectedFiles.
  ///
  /// In en, this message translates to:
  /// **'{count} items selected (total {size})'**
  String filesStatusSelectedFiles(int count, String size);

  /// No description provided for @filesStatusSelectedMixed.
  ///
  /// In en, this message translates to:
  /// **'{count} items selected ({size})'**
  String filesStatusSelectedMixed(int count, String size);

  /// No description provided for @filesNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get filesNameLabel;

  /// No description provided for @filesRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get filesRemove;

  /// No description provided for @filesMount.
  ///
  /// In en, this message translates to:
  /// **'Mount'**
  String get filesMount;

  /// No description provided for @filesUnmount.
  ///
  /// In en, this message translates to:
  /// **'Unmount'**
  String get filesUnmount;

  /// No description provided for @filesEject.
  ///
  /// In en, this message translates to:
  /// **'Eject'**
  String get filesEject;

  /// No description provided for @boxedExpanderRows.
  ///
  /// In en, this message translates to:
  /// **'Expander Rows'**
  String get boxedExpanderRows;

  /// No description provided for @boxedPropertyRows.
  ///
  /// In en, this message translates to:
  /// **'Property Rows'**
  String get boxedPropertyRows;

  /// No description provided for @boxedButtonRows.
  ///
  /// In en, this message translates to:
  /// **'Button Rows'**
  String get boxedButtonRows;

  /// No description provided for @toastsDismissAll.
  ///
  /// In en, this message translates to:
  /// **'Dismiss all Toasts'**
  String get toastsDismissAll;

  /// No description provided for @toastsDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get toastsDismiss;

  /// No description provided for @avatarSelectTitle.
  ///
  /// In en, this message translates to:
  /// **'Select an Avatar'**
  String get avatarSelectTitle;

  /// No description provided for @avatarSaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Save Avatar'**
  String get avatarSaveTitle;

  /// No description provided for @avatarExportError.
  ///
  /// In en, this message translates to:
  /// **'Could not export avatar'**
  String get avatarExportError;

  /// No description provided for @progressBarOsdDeterminate.
  ///
  /// In en, this message translates to:
  /// **'Use Determinate Progress'**
  String get progressBarOsdDeterminate;

  /// No description provided for @styleClassesHint.
  ///
  /// In en, this message translates to:
  /// **'Hover over widgets to see their exact style class names'**
  String get styleClassesHint;

  /// No description provided for @styleClassesButtonsDesc.
  ///
  /// In en, this message translates to:
  /// **'The \"flat\", \"suggested-action\" and \"destructive-action\" style classes can be used together with \"pill\" or \"circular\".\n\nThe \"opaque\" style class allows creating buttons with custom colors that look similar to \"suggested-action\".'**
  String get styleClassesButtonsDesc;

  /// No description provided for @styleClassesRegular.
  ///
  /// In en, this message translates to:
  /// **'Regular'**
  String get styleClassesRegular;

  /// No description provided for @styleClassesFlat.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get styleClassesFlat;

  /// No description provided for @styleClassesSuggested.
  ///
  /// In en, this message translates to:
  /// **'Suggested'**
  String get styleClassesSuggested;

  /// No description provided for @styleClassesDestructive.
  ///
  /// In en, this message translates to:
  /// **'Destructive'**
  String get styleClassesDestructive;

  /// No description provided for @styleClassesPillButton.
  ///
  /// In en, this message translates to:
  /// **'Pill Button'**
  String get styleClassesPillButton;

  /// No description provided for @styleClassesEntries.
  ///
  /// In en, this message translates to:
  /// **'Entries'**
  String get styleClassesEntries;

  /// No description provided for @styleClassesSuccess.
  ///
  /// In en, this message translates to:
  /// **'Success'**
  String get styleClassesSuccess;

  /// No description provided for @styleClassesWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning'**
  String get styleClassesWarning;

  /// No description provided for @styleClassesError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get styleClassesError;

  /// No description provided for @styleClassesRound.
  ///
  /// In en, this message translates to:
  /// **'Round'**
  String get styleClassesRound;

  /// No description provided for @styleClassesOsd.
  ///
  /// In en, this message translates to:
  /// **'OSD'**
  String get styleClassesOsd;

  /// No description provided for @styleClassesToggleGroupsDesc.
  ///
  /// In en, this message translates to:
  /// **'The \"flat\", \"round\" and \"osd\" style classes can all be used together'**
  String get styleClassesToggleGroupsDesc;

  /// No description provided for @styleClassesLinkedControls.
  ///
  /// In en, this message translates to:
  /// **'Linked Controls'**
  String get styleClassesLinkedControls;

  /// No description provided for @styleClassesLinkedControlsDesc.
  ///
  /// In en, this message translates to:
  /// **'The \"linked\" style on GtkBox and similar containers allows visually joining related button-like and entry-like widgets'**
  String get styleClassesLinkedControlsDesc;

  /// No description provided for @styleClassesEntry.
  ///
  /// In en, this message translates to:
  /// **'Entry'**
  String get styleClassesEntry;

  /// No description provided for @styleClassesButton.
  ///
  /// In en, this message translates to:
  /// **'Button'**
  String get styleClassesButton;

  /// No description provided for @styleClassesStreet.
  ///
  /// In en, this message translates to:
  /// **'Street'**
  String get styleClassesStreet;

  /// No description provided for @styleClassesCity.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get styleClassesCity;

  /// No description provided for @styleClassesProvince.
  ///
  /// In en, this message translates to:
  /// **'Province'**
  String get styleClassesProvince;

  /// No description provided for @styleClassesLabels.
  ///
  /// In en, this message translates to:
  /// **'Labels'**
  String get styleClassesLabels;

  /// No description provided for @styleClassesTitle1.
  ///
  /// In en, this message translates to:
  /// **'Title 1'**
  String get styleClassesTitle1;

  /// No description provided for @styleClassesTitle2.
  ///
  /// In en, this message translates to:
  /// **'Title 2'**
  String get styleClassesTitle2;

  /// No description provided for @styleClassesTitle3.
  ///
  /// In en, this message translates to:
  /// **'Title 3'**
  String get styleClassesTitle3;

  /// No description provided for @styleClassesTitle4.
  ///
  /// In en, this message translates to:
  /// **'Title 4'**
  String get styleClassesTitle4;

  /// No description provided for @styleClassesMonospace.
  ///
  /// In en, this message translates to:
  /// **'Monospace'**
  String get styleClassesMonospace;

  /// No description provided for @styleClassesNumeric.
  ///
  /// In en, this message translates to:
  /// **'Numeric (1234567890)'**
  String get styleClassesNumeric;

  /// No description provided for @styleClassesAccent.
  ///
  /// In en, this message translates to:
  /// **'Accent'**
  String get styleClassesAccent;

  /// No description provided for @styleClassesDocumentText.
  ///
  /// In en, this message translates to:
  /// **'This is a document paragraph. It should be used for the app\'s main content.'**
  String get styleClassesDocumentText;

  /// No description provided for @styleClassesHeading.
  ///
  /// In en, this message translates to:
  /// **'Heading'**
  String get styleClassesHeading;

  /// No description provided for @styleClassesBodyText.
  ///
  /// In en, this message translates to:
  /// **'This is a paragraph of body copy, to be used for medium-long text such as descriptions in the UI.'**
  String get styleClassesBodyText;

  /// No description provided for @styleClassesCaptionHeading.
  ///
  /// In en, this message translates to:
  /// **'Caption Heading'**
  String get styleClassesCaptionHeading;

  /// No description provided for @styleClassesCaptionText.
  ///
  /// In en, this message translates to:
  /// **'Caption body text, to be used for body copy on image captions and the like'**
  String get styleClassesCaptionText;

  /// No description provided for @styleClassesDimmedText.
  ///
  /// In en, this message translates to:
  /// **'This is a dimmed paragraph, mostly used for secondary labels or descriptions.'**
  String get styleClassesDimmedText;

  /// No description provided for @styleClassesCardsAndLists.
  ///
  /// In en, this message translates to:
  /// **'Cards and Boxed Lists'**
  String get styleClassesCardsAndLists;

  /// No description provided for @styleClassesCardsAndListsDesc.
  ///
  /// In en, this message translates to:
  /// **'The \"boxed-list\" style class can be used with GtkListBox to create boxed lists.\n\nThe \"card\" style class can be used to achieve the same style with GtkBox or similar containers, and with GtkButton. If used together with \"activatable\" style class, or on a GtkButton, the card will also have hover and press styles.'**
  String get styleClassesCardsAndListsDesc;

  /// No description provided for @styleClassesCard.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get styleClassesCard;

  /// No description provided for @styleClassesCardActivatable.
  ///
  /// In en, this message translates to:
  /// **'Card (Activatable)'**
  String get styleClassesCardActivatable;

  /// No description provided for @styleClassesCardButton.
  ///
  /// In en, this message translates to:
  /// **'Card (Button)'**
  String get styleClassesCardButton;

  /// No description provided for @styleClassesRow.
  ///
  /// In en, this message translates to:
  /// **'Row'**
  String get styleClassesRow;

  /// No description provided for @styleClassesRowActivatable.
  ///
  /// In en, this message translates to:
  /// **'Row (Activatable)'**
  String get styleClassesRowActivatable;

  /// No description provided for @styleClassesAppIcons.
  ///
  /// In en, this message translates to:
  /// **'App Icons'**
  String get styleClassesAppIcons;

  /// No description provided for @styleClassesAppIconsDesc.
  ///
  /// In en, this message translates to:
  /// **'The \"icon-dropshadow\" style class ensures legibility when displaying app icons. For 32x32 and smaller app icons, \"lowres-icon\" should be used instead.'**
  String get styleClassesAppIconsDesc;

  /// No description provided for @styleClassesCheckButtons.
  ///
  /// In en, this message translates to:
  /// **'Check Buttons'**
  String get styleClassesCheckButtons;

  /// No description provided for @styleClassesCheckButtonsDesc.
  ///
  /// In en, this message translates to:
  /// **'The \"selection-mode\" style class can be used with GtkCheckButton to make them large and round'**
  String get styleClassesCheckButtonsDesc;

  /// No description provided for @styleClassesSelectionMode.
  ///
  /// In en, this message translates to:
  /// **'Selection Mode'**
  String get styleClassesSelectionMode;

  /// No description provided for @styleClassesToolbars.
  ///
  /// In en, this message translates to:
  /// **'Toolbars'**
  String get styleClassesToolbars;

  /// No description provided for @styleClassesToolbarsDesc.
  ///
  /// In en, this message translates to:
  /// **'The \"toolbar\" style class on GtkBox and similar containers gives the same padding, spacing and button appearance as GtkHeaderBar and GtkActionBar have. A toolbar can additionally have the \"osd\" style class, useful for floating media controls.\n\nThe \"raised\" style class can be used to make a button inside a toolbar use default appearance instead.'**
  String get styleClassesToolbarsDesc;

  /// No description provided for @styleClassesBackgrounds.
  ///
  /// In en, this message translates to:
  /// **'Backgrounds'**
  String get styleClassesBackgrounds;

  /// No description provided for @styleClassesBackgroundsDesc.
  ///
  /// In en, this message translates to:
  /// **'These style classes can be applied to any widgets that need the specific background and text color'**
  String get styleClassesBackgroundsDesc;

  /// No description provided for @styleClassesBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get styleClassesBackground;

  /// No description provided for @styleClassesView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get styleClassesView;

  /// No description provided for @styleClassesMisc.
  ///
  /// In en, this message translates to:
  /// **'Misc'**
  String get styleClassesMisc;

  /// No description provided for @styleClassesStatusPages.
  ///
  /// In en, this message translates to:
  /// **'Status Pages'**
  String get styleClassesStatusPages;

  /// No description provided for @styleClassesCompact.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get styleClassesCompact;

  /// No description provided for @styleClassesCompactDesc.
  ///
  /// In en, this message translates to:
  /// **'This status page has the \"compact\" style class'**
  String get styleClassesCompactDesc;

  /// No description provided for @styleClassesRegularStatusDesc.
  ///
  /// In en, this message translates to:
  /// **'This is a regular status page for comparison'**
  String get styleClassesRegularStatusDesc;

  /// No description provided for @styleClassesSidebarDesc.
  ///
  /// In en, this message translates to:
  /// **'Select an item from the sidebar'**
  String get styleClassesSidebarDesc;

  /// No description provided for @styleClassesDevWindow.
  ///
  /// In en, this message translates to:
  /// **'Development Window'**
  String get styleClassesDevWindow;

  /// No description provided for @styleClassesDevWindowDesc.
  ///
  /// In en, this message translates to:
  /// **'\"devel\" style class on GtkWindow'**
  String get styleClassesDevWindowDesc;

  /// No description provided for @styleClassesOsdProgress.
  ///
  /// In en, this message translates to:
  /// **'OSD Progress Bar'**
  String get styleClassesOsdProgress;

  /// No description provided for @styleClassesOsdProgressDesc.
  ///
  /// In en, this message translates to:
  /// **'\"osd\" style class on GtkProgressBar'**
  String get styleClassesOsdProgressDesc;

  /// No description provided for @consoleRunLiveDemo.
  ///
  /// In en, this message translates to:
  /// **'Run Live Demo'**
  String get consoleRunLiveDemo;

  /// No description provided for @consoleInlineBlockTitle.
  ///
  /// In en, this message translates to:
  /// **'Inline Flutter Graphic Block'**
  String get consoleInlineBlockTitle;

  /// No description provided for @consoleInlineBlockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Images, charts & interactive widgets inside terminal scrollback'**
  String get consoleInlineBlockSubtitle;

  /// No description provided for @consoleWebFileManagerUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Opening folders in the file manager is not supported on Web.'**
  String get consoleWebFileManagerUnsupported;

  /// No description provided for @textEditorCursorPos.
  ///
  /// In en, this message translates to:
  /// **'Ln {line}, Col {column}'**
  String textEditorCursorPos(int line, int column);

  /// No description provided for @textEditorSpaces.
  ///
  /// In en, this message translates to:
  /// **'Spaces: {width}'**
  String textEditorSpaces(int width);

  /// No description provided for @textEditorTabs.
  ///
  /// In en, this message translates to:
  /// **'Tabs: {width}'**
  String textEditorTabs(int width);

  /// No description provided for @dndShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share from Adwaitter Demo'**
  String get dndShareTitle;

  /// No description provided for @dndDroppedFileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'[{time}] File: {path}'**
  String dndDroppedFileSubtitle(String time, String path);

  /// No description provided for @dndDroppedTextSubtitle.
  ///
  /// In en, this message translates to:
  /// **'[{time}] Dropped text'**
  String dndDroppedTextSubtitle(String time);

  /// No description provided for @dndFilesReadyToShare.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file ready to share} other{{count} files ready to share}}'**
  String dndFilesReadyToShare(int count);

  /// No description provided for @dndEmojiSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected: {emoji}'**
  String dndEmojiSelected(String emoji);

  /// No description provided for @dndEmojiPick.
  ///
  /// In en, this message translates to:
  /// **'Pick {emoji}'**
  String dndEmojiPick(String emoji);

  /// No description provided for @dndFileSizeBytes.
  ///
  /// In en, this message translates to:
  /// **'{bytes} bytes'**
  String dndFileSizeBytes(int bytes);

  /// No description provided for @dndDropHereTitle.
  ///
  /// In en, this message translates to:
  /// **'Drop files or text here'**
  String get dndDropHereTitle;

  /// No description provided for @dndDropHereSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Supports multi-file drops and plain text / URLs'**
  String get dndDropHereSubtitle;

  /// No description provided for @dndDroppedItemsTitle.
  ///
  /// In en, this message translates to:
  /// **'Dropped Items'**
  String get dndDroppedItemsTitle;

  /// No description provided for @dndNothingDropped.
  ///
  /// In en, this message translates to:
  /// **'Nothing dropped yet'**
  String get dndNothingDropped;

  /// No description provided for @mediaLoopShuffleValue.
  ///
  /// In en, this message translates to:
  /// **'Loop: {loop}  •  Shuffle: {shuffle}'**
  String mediaLoopShuffleValue(String loop, String shuffle);

  /// No description provided for @mediaLoopNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get mediaLoopNone;

  /// No description provided for @mediaLoopPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Playlist'**
  String get mediaLoopPlaylist;

  /// No description provided for @mediaLoopTrack.
  ///
  /// In en, this message translates to:
  /// **'Track'**
  String get mediaLoopTrack;

  /// No description provided for @mediaOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get mediaOn;

  /// No description provided for @mediaOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get mediaOff;

  /// No description provided for @notifDefaultBody.
  ///
  /// In en, this message translates to:
  /// **'Interactive system notification from Libadwaitter.'**
  String get notifDefaultBody;

  /// No description provided for @notifPriorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get notifPriorityLow;

  /// No description provided for @notifPriorityNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get notifPriorityNormal;

  /// No description provided for @notifPriorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get notifPriorityHigh;

  /// No description provided for @notifPriorityUrgent.
  ///
  /// In en, this message translates to:
  /// **'Urgent'**
  String get notifPriorityUrgent;

  /// No description provided for @notifActionOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get notifActionOpen;

  /// No description provided for @notifActionAck.
  ///
  /// In en, this message translates to:
  /// **'Acknowledge'**
  String get notifActionAck;

  /// No description provided for @notifStatusUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Unsupported'**
  String get notifStatusUnsupported;

  /// No description provided for @notifStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get notifStatusCancelled;

  /// No description provided for @notifStatusError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get notifStatusError;

  /// No description provided for @notifEventTappedBody.
  ///
  /// In en, this message translates to:
  /// **'Tapped notification body'**
  String get notifEventTappedBody;

  /// No description provided for @notifEventClickedAction.
  ///
  /// In en, this message translates to:
  /// **'Clicked action \"{action}\"'**
  String notifEventClickedAction(String action);

  /// No description provided for @notifWithdrawErrorToast.
  ///
  /// In en, this message translates to:
  /// **'Could not withdraw notification ({status})'**
  String notifWithdrawErrorToast(String status);

  /// No description provided for @trayCheckingWin.
  ///
  /// In en, this message translates to:
  /// **'Checking Windows notification area bridge...'**
  String get trayCheckingWin;

  /// No description provided for @trayCheckingLinux.
  ///
  /// In en, this message translates to:
  /// **'Checking D-Bus StatusNotifierWatcher...'**
  String get trayCheckingLinux;

  /// No description provided for @trayAvailableWin.
  ///
  /// In en, this message translates to:
  /// **'Available (Windows Shell_NotifyIconW active)'**
  String get trayAvailableWin;

  /// No description provided for @trayAvailableLinux.
  ///
  /// In en, this message translates to:
  /// **'Available (StatusNotifierHost / AppIndicator detected)'**
  String get trayAvailableLinux;

  /// No description provided for @trayUnavailableWin.
  ///
  /// In en, this message translates to:
  /// **'Unavailable (Windows desktop runner required)'**
  String get trayUnavailableWin;

  /// No description provided for @trayUnavailableLinux.
  ///
  /// In en, this message translates to:
  /// **'Unavailable (Linux desktop with AppIndicator / SNI host required)'**
  String get trayUnavailableLinux;

  /// No description provided for @trayShowIconDescWin.
  ///
  /// In en, this message translates to:
  /// **'Registers a Shell_NotifyIconW tray icon and Win32 popup menu'**
  String get trayShowIconDescWin;

  /// No description provided for @trayShowIconDescLinux.
  ///
  /// In en, this message translates to:
  /// **'Publishes org.kde.StatusNotifierItem + com.canonical.dbusmenu'**
  String get trayShowIconDescLinux;

  /// No description provided for @trayTooltip.
  ///
  /// In en, this message translates to:
  /// **'Adwaitter Demo — Running in background'**
  String get trayTooltip;

  /// No description provided for @trayMenuShow.
  ///
  /// In en, this message translates to:
  /// **'Show Adwaitter Demo'**
  String get trayMenuShow;

  /// No description provided for @trayMenuPing.
  ///
  /// In en, this message translates to:
  /// **'Send Ping'**
  String get trayMenuPing;

  /// No description provided for @trayMenuPingCount.
  ///
  /// In en, this message translates to:
  /// **'Send Ping ({count})'**
  String trayMenuPingCount(int count);

  /// No description provided for @trayMenuRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove Tray Icon'**
  String get trayMenuRemove;

  /// No description provided for @trayShowFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not register system tray icon'**
  String get trayShowFailed;

  /// No description provided for @trayEventRegistered.
  ///
  /// In en, this message translates to:
  /// **'Tray icon registered'**
  String get trayEventRegistered;

  /// No description provided for @trayEventRemoved.
  ///
  /// In en, this message translates to:
  /// **'Tray icon removed'**
  String get trayEventRemoved;

  /// No description provided for @trayEventActivated.
  ///
  /// In en, this message translates to:
  /// **'Tray icon activated (primary click)'**
  String get trayEventActivated;

  /// No description provided for @trayEventMenuClicked.
  ///
  /// In en, this message translates to:
  /// **'Menu item clicked: \"{id}\"'**
  String trayEventMenuClicked(String id);

  /// No description provided for @trayEventHidden.
  ///
  /// In en, this message translates to:
  /// **'Window hidden to background'**
  String get trayEventHidden;

  /// No description provided for @trayEventRestored.
  ///
  /// In en, this message translates to:
  /// **'Window restored from background'**
  String get trayEventRestored;

  /// No description provided for @polkitNotChecked.
  ///
  /// In en, this message translates to:
  /// **'Not checked yet'**
  String get polkitNotChecked;

  /// No description provided for @polkitNoCommandYet.
  ///
  /// In en, this message translates to:
  /// **'No command executed yet'**
  String get polkitNoCommandYet;

  /// No description provided for @polkitWaitingUac.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Windows UAC confirmation...'**
  String get polkitWaitingUac;

  /// No description provided for @polkitWaitingPolkit.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Polkit authentication...'**
  String get polkitWaitingPolkit;

  /// No description provided for @polkitCheckingSilently.
  ///
  /// In en, this message translates to:
  /// **'Checking authorization silently...'**
  String get polkitCheckingSilently;

  /// No description provided for @polkitAuthGrantedUac.
  ///
  /// In en, this message translates to:
  /// **'Authorized (UAC granted)'**
  String get polkitAuthGrantedUac;

  /// No description provided for @polkitAuthGrantedPolkit.
  ///
  /// In en, this message translates to:
  /// **'Authorized (Polkit granted)'**
  String get polkitAuthGrantedPolkit;

  /// No description provided for @polkitRunningCmd.
  ///
  /// In en, this message translates to:
  /// **'Running {command}...'**
  String polkitRunningCmd(String command);

  /// No description provided for @polkitExitCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Exit code: {code}'**
  String polkitExitCodeLabel(int code);

  /// No description provided for @polkitSubtitleNoPrompt.
  ///
  /// In en, this message translates to:
  /// **'{command} (no elevation prompt)'**
  String polkitSubtitleNoPrompt(String command);

  /// No description provided for @polkitSubtitleElevatedUac.
  ///
  /// In en, this message translates to:
  /// **'whoami /priv (elevated administrator token)'**
  String get polkitSubtitleElevatedUac;

  /// No description provided for @polkitSubtitlePkexec.
  ///
  /// In en, this message translates to:
  /// **'pkexec id -un (should output \"root\")'**
  String get polkitSubtitlePkexec;

  /// No description provided for @polkitExampleExecWin.
  ///
  /// In en, this message translates to:
  /// **'e.g. whoami, cmd, notepad'**
  String get polkitExampleExecWin;

  /// No description provided for @polkitExampleExecLinux.
  ///
  /// In en, this message translates to:
  /// **'e.g. id, whoami, gnome-calculator'**
  String get polkitExampleExecLinux;

  /// No description provided for @polkitExampleArgsWin.
  ///
  /// In en, this message translates to:
  /// **'e.g. /priv'**
  String get polkitExampleArgsWin;

  /// No description provided for @polkitExampleArgsLinux.
  ///
  /// In en, this message translates to:
  /// **'e.g. -un'**
  String get polkitExampleArgsLinux;

  /// No description provided for @polkitUnsupportedPlatform.
  ///
  /// In en, this message translates to:
  /// **'Privilege elevation is only available on Linux (Polkit) and Windows (UAC).'**
  String get polkitUnsupportedPlatform;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
