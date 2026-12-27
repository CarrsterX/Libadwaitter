import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:example/features/carousel/carousel_page.dart';
import 'package:example/features/display/toast_page.dart';
import 'package:example/features/miscellaneous/animations_page.dart';
import 'package:example/features/miscellaneous/style_classes/style_classes_page.dart';
import 'package:example/features/system/drag_drop_page.dart';
import 'package:example/features/tab_view/tab_view_demo_window.dart';
import 'package:example/l10n/generated/app_localizations.dart';
import 'package:example/main.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

Widget _wrapDemoTestApp(Widget child, {Locale locale = const Locale('en')}) {
  return AdwApplication(
    locale: locale,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: AdwWindow(child: child),
  );
}

void main() {
  testWidgets('AdwaitaDemoApplication renders initial demo window',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const AdwaitaDemoApplication());
    await tester.pumpAndSettle();

    expect(find.byType(AdwApplication), findsOneWidget);
    expect(find.byType(AdwNavigationSplitView), findsOneWidget);
  });

  testWidgets(
    'MediaPlayerPage bottom sheet follows Android predictive back in DemoWindow',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const AdwaitaDemoApplication());
      await tester.pumpAndSettle();

      // If starting on content page, navigate back to sidebar first
      final navScope = AdwNavigationViewScope.maybeOf(
        tester.element(find.byType(AdwHeaderBar).first),
      );
      if (navScope != null && navScope.canPop) {
        navScope.controller.pop();
        await tester.pumpAndSettle();
      }

      // Scroll to and tap Media Player in collapsed sidebar
      final mediaItem = find.text('Media Player');
      await tester.dragUntilVisible(
        mediaItem,
        find.byType(SingleChildScrollView).first,
        const Offset(0, -300),
      );
      await tester.tap(mediaItem);
      await tester.pumpAndSettle();

      // Expand Now Playing sheet
      await tester.tap(find.text('Expand Now Playing'));
      await tester.pumpAndSettle();
      expect(find.byType(AdwNowPlayingView), findsOneWidget);

      // Open Queue sidebar first and dismiss it with predictive back
      final queueBtn = find.byIcon(AdwIcons.view_list_symbolic);
      if (queueBtn.evaluate().isNotEmpty) {
        await tester.tap(queueBtn.first);
        await tester.pumpAndSettle();
        expect(find.byType(AdwMediaQueuePanel), findsOneWidget);

        final codec0 = const StandardMethodCodec();
        bool? queueHandled;
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/backgesture',
          codec0.encodeMethodCall(
            const MethodCall('startBackGesture', <String, dynamic>{
              'touchOffset': <double>[10.0, 400.0],
              'progress': 0.0,
              'swipeEdge': 0,
            }),
          ),
          (ByteData? data) {
            if (data != null) {
              queueHandled = codec0.decodeEnvelope(data) as bool?;
            }
          },
        );
        expect(queueHandled, isTrue);
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/backgesture',
          codec0.encodeMethodCall(const MethodCall('commitBackGesture')),
          (_) {},
        );
        await tester.pumpAndSettle();
        expect(find.byType(AdwNowPlayingView), findsOneWidget);
      }

      final codec = const StandardMethodCodec();
      bool? startHandled;
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        codec.encodeMethodCall(
          const MethodCall('startBackGesture', <String, dynamic>{
            'touchOffset': <double>[10.0, 400.0],
            'progress': 0.0,
            'swipeEdge': 0,
          }),
        ),
        (ByteData? data) {
          if (data != null) {
            startHandled = codec.decodeEnvelope(data) as bool?;
          }
        },
      );
      expect(startHandled, isTrue);

      final fullTop = tester.getTopLeft(find.byType(AdwNowPlayingView)).dy;
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        codec.encodeMethodCall(
          const MethodCall('updateBackGestureProgress', <String, dynamic>{
            'touchOffset': <double>[100.0, 400.0],
            'progress': 0.4,
            'swipeEdge': 0,
          }),
        ),
        (_) {},
      );
      await tester.pump();
      final midTop = tester.getTopLeft(find.byType(AdwNowPlayingView)).dy;
      expect(midTop, greaterThan(fullTop + 100.0));

      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        codec.encodeMethodCall(const MethodCall('commitBackGesture')),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdwNowPlayingView), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('Main menu Inspector action shows toast inside AdwWindow (EX-C1)',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const AdwaitaDemoApplication());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(AdwIcons.open_menu_symbolic));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Inspector'));
    await tester.pumpAndSettle();

    expect(
      find.text('Resize or use Flutter DevTools to inspect'),
      findsOneWidget,
    );
  });

  testWidgets(
    'ToastPage Undo after navigating away replaces toast without error (EX-C2, EX-H7)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const AdwaitaDemoApplication());
      await tester.pumpAndSettle();

      final toastsNav = find.text('Toasts');
      await tester.dragUntilVisible(
        toastsNav,
        find.byType(ListView).first,
        const Offset(0, -200),
      );
      await tester.tap(toastsNav);
      await tester.pumpAndSettle();
      expect(find.byType(ToastPage), findsOneWidget);

      // Tap Show on "Toast with Action" (second Show button).
      final showButtons = find.text('Show');
      await tester.tap(showButtons.at(1));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);

      // Navigate away so ToastPage is disposed while toast stays active.
      final welcomeNav = find.text('Welcome');
      await tester.dragUntilVisible(
        welcomeNav,
        find.byType(ListView).first,
        const Offset(0, 300),
      );
      await tester.tap(welcomeNav);
      await tester.pumpAndSettle();
      expect(find.byType(ToastPage), findsNothing);

      // Click Undo on the still-visible toast — must not throw and must replace.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
      expect(find.textContaining('Undoing'), findsOneWidget);
    },
  );

  testWidgets('AnimationsPage spring mode plays and skips cleanly (EX-C3)',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_wrapDemoTestApp(const AnimationsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Spring'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(AdwIcons.media_playback_start_symbolic));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byIcon(AdwIcons.media_skip_forward_symbolic));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'CarouselPage settings page does not overflow on short landscape viewport (EX-H10)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(640, 340));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_wrapDemoTestApp(const CarouselPage()));
      await tester.pumpAndSettle();

      // Swipe to settings page (page 2).
      await tester.drag(find.byType(AdwCarousel), const Offset(-400, 0));
      await tester.pumpAndSettle();

      expect(find.text('Navigation Buttons'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TabViewDemoWindow context menu does not overflow on unpinned tab (EX-C4, EX-C5)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapDemoTestApp(
          Builder(
            builder: (context) => Center(
              child: AdwButton.pill(
                onPressed: () => openTabViewDemoWindow(context),
                child: const Text('Launch Tabs'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Launch Tabs'));
      await tester.pumpAndSettle();
      expect(find.byType(AdwTabBar), findsOneWidget);

      // Right-click the first unpinned tab inside AdwTabBar.
      final firstTabTitle = find
          .descendant(
            of: find.byType(AdwTabBar),
            matching: find.textContaining('Tab '),
          )
          .first;
      await tester.tap(firstTabTitle, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();

      expect(find.text('Close'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Close via menu and back button to verify clean disposal.
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(AdwIcons.go_previous_symbolic));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'StyleClassesPage dialog renders localized Spanish labels cleanly (EX-H13..H15)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapDemoTestApp(
          const StyleClassesPage(),
          locale: const Locale('es'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Probar demo'));
      await tester.pumpAndSettle();

      expect(find.text('Clases de estilo'), findsWidgets);
      expect(find.text('Botón píldora'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DragDropPage uses AdwPreferencesPage header without nested AdwStatusPage (EX-M2)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_wrapDemoTestApp(const DragDropPage()));
      await tester.pumpAndSettle();

      expect(find.byType(AdwPreferencesPage), findsOneWidget);
      expect(find.byType(AdwStatusPage), findsNothing);
      expect(find.text('Dropped Items'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
