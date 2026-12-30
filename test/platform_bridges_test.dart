import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

void main() {
  setUp(() {
    LibadwaitterDartPlugin.resetForTesting();
    LibadwaitterDartPlugin.registerWith();
  });

  tearDown(() {
    LibadwaitterDartPlugin.resetForTesting();
    debugDefaultTargetPlatformOverride = null;
  });

  test('LibadwaitterDartPlugin.registerWith wires all native delegates', () {
    expect(
        AdwDesktopSettings.delegate, isA<AdwNativeDesktopSettingsDelegate>());
    expect(AdwStyleManager.delegate, isA<AdwNativeStyleDelegate>());
    expect(AdwWindowController.defaultFactory, isNotNull);
    expect(AdwSubWindowManager.nativeWindowingDelegate, isNotNull);
    expect(
      AdwTextSelectionControls.platformDelegate,
      isA<AdwNativeTextPlatformDelegate>(),
    );
  });

  testWidgets(
      'AdwNativeStyleDelegate syncs Windows appearance, live updates, and skips Apple platforms',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      const styleChannel = MethodChannel('libadwaitter/style');
      final recordedCalls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(styleChannel, (MethodCall call) async {
        recordedCalls.add(call.method);
        if (call.method == 'getSystemAppearance') {
          return <String, Object>{
            'colorScheme': 'prefer-dark',
            'accentColor': 'purple',
            'highContrast': false,
            'dynamicAccentLight': 0xFF2E2E51,
            'dynamicAccentDark': 0xFF404071,
          };
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(styleChannel, null);
      });

      late AdwColorScheme colors;
      await tester.pumpWidget(
        AdwApplication(
          home: AdwWindow(
            child: Builder(
              builder: (context) {
                colors = AdwTheme.of(context).colors;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(colors.isDark, isTrue);
      expect(AdwStyleManager.instance.accentColor, AdwAccentColor.purple);
      expect(colors.accentColor, const Color(0xFF404071));

      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'libadwaitter/style',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onSystemAppearanceChanged', <String, Object>{
            'colorScheme': 'prefer-light',
            'accentColor': 'blue',
            'highContrast': false,
            'dynamicAccentLight': 0xFF0078D4,
            'dynamicAccentDark': 0xFF60CDFF,
          }),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();

      expect(colors.isDark, isFalse);
      expect(AdwStyleManager.instance.accentColor, AdwAccentColor.blue);
      expect(colors.accentColor, const Color(0xFF0078D4));

      // Apple platforms must not invoke libadwaitter/style.
      recordedCalls.clear();
      for (final platform in const [TargetPlatform.macOS, TargetPlatform.iOS]) {
        AdwStyleManager.resetForTesting();
        debugDefaultTargetPlatformOverride = platform;
        await tester.pumpWidget(
          const AdwApplication(
            home: AdwWindow(child: SizedBox.shrink()),
          ),
        );
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
      expect(recordedCalls, isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'AdwNativeStyleDelegate syncs Android multi-window mode and window background',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1.0;
      tester.view.padding = const FakeViewPadding(top: 32, bottom: 0);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetPadding();
      });

      const styleChannel = MethodChannel('libadwaitter/style');
      final bgColors = <int>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(styleChannel, (MethodCall call) async {
        if (call.method == 'isInMultiWindowMode') return true;
        if (call.method == 'setWindowBackground' && call.arguments is Map) {
          bgColors.add((call.arguments as Map)['color'] as int);
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(styleChannel, null);
      });

      await tester.pumpWidget(
        const AdwApplication(
          home: AdwWindow(
            headerBar: AdwHeaderBar(title: Text('DesktopAndroid')),
            child: Center(child: Text('Body')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.getRect(find.byType(AdwHeaderBar)).top, 0.0);
      expect(bgColors, isNotEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'AdwNativeDesktopSettingsDelegate syncs settings channel and live updates',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      const settingsChannel = MethodChannel('libadwaitter/settings');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(settingsChannel, (MethodCall call) async {
        switch (call.method) {
          case 'getAnimationSettings':
            return <String, Object>{
              'enableAnimations': false,
              'durationFactor': 0.5,
              'desktop': 'GNOME',
            };
          case 'getWindowButtonLayout':
            return 'close:';
          case 'getAccessibilitySettings':
            return <String, Object>{
              'textScalingFactor': 1.25,
              'overlayScrolling': false,
              'showStatusShapes': true,
            };
          default:
            return null;
        }
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(settingsChannel, null);
      });

      await tester.pumpWidget(
        const AdwApplication(home: AdwWindow(child: SizedBox.shrink())),
      );
      await tester.pumpAndSettle();

      expect(
        AdwDesktopSettings.animationSettings.value.enableAnimations,
        isFalse,
      );
      expect(
        AdwDesktopSettings.windowButtonLayout.value.startButtons,
        ['close'],
      );
      expect(AdwDesktopSettings.textScalingFactor.value, 1.25);
      expect(AdwDesktopSettings.overlayScrolling.value, isFalse);
      expect(AdwDesktopSettings.showStatusShapes.value, isTrue);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'AdwNativeWindowController invokes window channel actions using viewId only',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      const channel = MethodChannel('libadwaitter/window');
      final recordedMethods = <String>[];
      final createPayloads = <Map<Object?, Object?>>[];
      var nextViewId = 1;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        recordedMethods.add(call.method);
        if (call.method == 'createSubWindow' && call.arguments is Map) {
          createPayloads.add(call.arguments as Map<Object?, Object?>);
          return <String, Object>{'viewId': nextViewId++};
        }
        if (call.method == 'createPopupWindow') {
          return <String, Object>{'viewId': nextViewId++};
        }
        switch (call.method) {
          case 'isMaximized':
          case 'isFullscreen':
          case 'isTiled':
            return false;
          case 'isActive':
            return true;
          default:
            return null;
        }
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      await tester.pumpWidget(
        const AdwApplication(
          home: AdwWindow(
            headerBar: AdwHeaderBar(title: Text('Windows Native')),
            child: Center(child: Text('Body')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final controlButtons = find.byType(AdwWindowControlButton);
      expect(controlButtons, findsNWidgets(3));
      await tester.tap(controlButtons.at(0));
      await tester.pump();
      await tester.tap(controlButtons.at(1));
      await tester.pump();
      await tester.tap(controlButtons.at(2));
      await tester.pump();

      expect(
        recordedMethods,
        containsAllInOrder(<String>['minimize', 'maximize', 'close']),
      );

      final vid1 = await AdwNativeWindowController.createSubWindow(
        size: const Size(800, 600),
        title: 'Child 1',
        parentViewId: 0,
      );
      final vid2 = await AdwNativeWindowController.createSubWindow(
        size: const Size(640, 480),
        title: 'Child 2',
        parentViewId: 0,
        initialPosition: AdwWindowPosition.custom.name,
        position: const Offset(120, 80),
      );
      expect(vid1, 1);
      expect(vid2, 2);

      expect(createPayloads, hasLength(2));
      expect(createPayloads[0].containsKey('windowHandle'), isFalse);
      expect(createPayloads[0].containsKey('viewHandle'), isFalse);
      expect(createPayloads[0]['parentViewId'], 0);
      expect(createPayloads[0]['initialPosition'], 'centerOnParent');
      expect(createPayloads[0].containsKey('positionX'), isFalse);
      expect(createPayloads[1]['initialPosition'], 'custom');
      expect(createPayloads[1]['positionX'], 120.0);
      expect(createPayloads[1]['positionY'], 80.0);

      await AdwNativeWindowController.setSubWindowTitle(vid1!, 'Updated');
      await AdwNativeWindowController.activateSubWindow(vid1);
      await AdwNativeWindowController.destroySubWindow(vid1);
      expect(
        recordedMethods,
        containsAllInOrder(<String>[
          'setSubWindowTitle',
          'activateSubWindow',
          'destroySubWindow',
        ]),
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'AdwNativeTextPlatformDelegate uses valid text_actions & portal contracts (fixes ADW-C1)',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      const textActionsChannel = MethodChannel('libadwaitter/text_actions');
      const portalChannel = MethodChannel('libadwaitter/portal');
      final textCalls = <MethodCall>[];
      final portalCalls = <MethodCall>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(textActionsChannel,
              (MethodCall call) async {
        textCalls.add(call);
        if (call.method == 'getTextActions') {
          return <Map<String, Object>>[
            <String, Object>{
              'id': 'com.example/Translate',
              'label': 'Translate',
              'packageName': 'com.example',
              'className': 'com.example.TranslateActivity',
            },
          ];
        }
        if (call.method == 'performTextAction') {
          return 'Translated';
        }
        return null;
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(portalChannel, (MethodCall call) async {
        portalCalls.add(call);
        if (call.method == 'pickEmoji') {
          return <String, Object>{'status': 'granted', 'value': '🐧'};
        }
        if (call.method == 'share') {
          return <String, Object>{'status': 'granted'};
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(textActionsChannel, null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(portalChannel, null);
      });

      final delegate = AdwTextSelectionControls.platformDelegate!;
      final actions = await delegate.getTextActions();
      expect(actions, hasLength(1));
      expect(actions.first.label, 'Translate');
      expect(textCalls.last.method, 'getTextActions');

      final replaced = await delegate.performTextAction(
        actions.first,
        text: 'hello',
        readOnly: false,
      );
      expect(replaced, 'Translated');
      expect(textCalls.last.method, 'performTextAction');
      expect(textCalls.last.arguments, <String, Object>{
        'packageName': 'com.example',
        'className': 'com.example.TranslateActivity',
        'text': 'hello',
        'readOnly': false,
      });

      // Verify AdwTerminalView Linux right-click emoji picker uses
      // libadwaitter/portal pickEmoji and sends returned emoji to onInput.
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final terminalController = AdwTerminalController();
      addTearDown(terminalController.dispose);
      final sentInputs = <String>[];

      await tester.pumpWidget(
        AdwApplication(
          home: AdwWindow(
            child: AdwTerminalView(
              controller: terminalController,
              onInput: sentInputs.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final center = tester.getCenter(find.byType(AdwTerminalView));
      final gesture = await tester.startGesture(
        center,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Insert Emoji'));
      await tester.pumpAndSettle();

      expect(portalCalls.any((c) => c.method == 'pickEmoji'), isTrue);
      expect(sentInputs, ['🐧']);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
