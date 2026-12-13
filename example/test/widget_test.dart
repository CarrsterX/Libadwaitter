import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:example/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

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
}
