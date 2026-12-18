import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

List<AdwMediaTrack> _makeTracks() => const [
      AdwMediaTrack(
        id: 'track-1',
        title: 'Aurora Borealis',
        artist: 'GNOME Soundscape',
        album: 'Adwaita Sessions',
        duration: Duration(minutes: 3, seconds: 42),
      ),
      AdwMediaTrack(
        id: 'track-2',
        title: 'Wayland Drift',
        artist: 'Libadwaitter Ensemble',
        album: 'Adwaita Sessions',
        duration: Duration(minutes: 4, seconds: 15),
      ),
      AdwMediaTrack(
        id: 'track-3',
        title: 'Symbolic Echoes',
        artist: 'Desktop Collective',
        album: 'Open Standards',
        duration: Duration(minutes: 2, seconds: 58),
      ),
    ];

Widget _wrapApp(Widget child) {
  return AdwApplication(
    title: 'Media Player Test',
    home: AdwWindow(child: child),
  );
}

void main() {
  testWidgets(
      'AdwMediaPlayerController syncs metadata and state with AdwMediaSession',
      (
    tester,
  ) async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('libadwaitter/media');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    AdwMediaSession.setChannelForTesting(channel);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      AdwMediaSession.resetChannelForTesting();
    });

    final controller = AdwMediaPlayerController(
      initialTracks: _makeTracks(),
    );
    addTearDown(controller.dispose);

    await controller.play();
    expect(controller.isPlaying, isTrue);
    expect(calls.any((c) => c.method == 'setMetadata'), isTrue);
    expect(calls.any((c) => c.method == 'setPlaybackState'), isTrue);

    await controller.next();
    expect(controller.currentIndex, 1);
    expect(controller.currentTrack?.title, 'Wayland Drift');

    await controller.pause();
    expect(controller.isPlaying, isFalse);
  });

  testWidgets(
      'AdwMediaPlayerBar renders track info and responds to tap and controls', (
    tester,
  ) async {
    var tapped = false;
    final controller = AdwMediaPlayerController(
      config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
      initialTracks: _makeTracks(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(
        Column(
          children: [
            const Spacer(),
            AdwMediaPlayerBar(
              controller: controller,
              onTapTrack: () => tapped = true,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aurora Borealis'), findsOneWidget);
    expect(find.text('GNOME Soundscape'), findsOneWidget);

    await tester.tap(find.text('Aurora Borealis'));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);

    await controller.next();
    await tester.pumpAndSettle();
    expect(find.text('Wayland Drift'), findsOneWidget);
  });

  testWidgets(
      'AdwNowPlayingView shows empty state, queue panel, and custom slots', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapApp(
        const AdwNowPlayingView(
          config: AdwMediaPlayerConfig(syncSystemMediaSession: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No Media Loaded'), findsOneWidget);

    final controller = AdwMediaPlayerController(
      config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
      initialTracks: _makeTracks(),
    )..setShowQueue(true);
    addTearDown(controller.dispose);

    // Desktop width -> queue panel on right
    await tester.binding.setSurfaceSize(const Size(900, 640));
    await tester.pumpWidget(
      _wrapApp(
        AdwNowPlayingView(
          controller: controller,
          config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Up Next'), findsOneWidget);
    expect(find.text('Symbolic Echoes'), findsOneWidget);
    expect(find.byType(AdwWaveform), findsOneWidget);
    expect(find.byType(AdwMediaVolumeButton), findsOneWidget);

    // Tapping the volume button opens the popover slider
    await tester.tap(find.byType(AdwMediaVolumeButton));
    await tester.pumpAndSettle();
    expect(find.byType(AdwSlider), findsOneWidget);
    // Dismiss popover
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Default: flat header + elevated sidebar -> AdwOverlaySplitView wraps AdwToolbarView
    expect(
      find.ancestor(
        of: find.byType(AdwToolbarView),
        matching: find.byType(AdwOverlaySplitView),
      ),
      findsAtLeastNWidgets(1),
    );

    // Clicking a track in the queue selects and plays it
    await tester.tap(find.text('Symbolic Echoes'));
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 2);
    expect(controller.isPlaying, isTrue);

    // Spacebar toggles play/pause
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(controller.isPlaying, isFalse);

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
      'AdwMediaPlayerSheet expands AdwMediaPlayerBar into AdwNowPlayingView', (
    tester,
  ) async {
    final controller = AdwMediaPlayerController(
      config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
      initialTracks: _makeTracks(),
    );
    addTearDown(controller.dispose);

    await tester.binding.setSurfaceSize(const Size(900, 640));
    await tester.pumpWidget(
      _wrapApp(
        AdwMediaPlayerSheet(
          controller: controller,
          config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
          content: const Center(child: Text('Library Content')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Library Content'), findsOneWidget);
    expect(find.byType(AdwMediaPlayerBar), findsOneWidget);
    expect(find.byType(AdwNowPlayingView), findsNothing);

    // Tapping the bottom bar expands the sheet to AdwNowPlayingView
    await tester.tap(find.text('Aurora Borealis'));
    await tester.pumpAndSettle();
    expect(find.byType(AdwNowPlayingView), findsOneWidget);

    final headerBar = tester.widget<AdwHeaderBar>(
      find
          .descendant(
            of: find.byType(AdwNowPlayingView),
            matching: find.byType(AdwHeaderBar),
          )
          .first,
    );
    expect(headerBar.showWindowControls, isTrue);

    // Toggling queue on desktop centers the drag handle in remaining space.
    controller.toggleQueue();
    await tester.pumpAndSettle();
    final sheet = tester.widget<AdwBottomSheet>(find.byType(AdwBottomSheet));
    expect(
        sheet.dragHandleInsets, const EdgeInsetsDirectional.only(end: 300.0));

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('AdwMediaQueuePanel standalone and custom labels/slots', (
    tester,
  ) async {
    final controller = AdwMediaPlayerController(
      config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
      initialTracks: _makeTracks(),
    );
    addTearDown(controller.dispose);

    const customConfig = AdwMediaPlayerConfig(
      syncSystemMediaSession: false,
      labels: AdwMediaPlayerLabels(
        queueTitle: 'Cola de reproducción',
        emptyTitle: 'Sin medios',
      ),
    );

    // Standalone AdwMediaQueuePanel without AdwMediaPlayerScope
    await tester.pumpWidget(
      _wrapApp(
        AdwMediaQueuePanel(
          controller: controller,
          config: customConfig,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cola de reproducción'), findsOneWidget);
    expect(find.text('Aurora Borealis'), findsOneWidget);

    // AdwNowPlayingView with custom atom override slots
    await tester.binding.setSurfaceSize(const Size(900, 640));
    await tester.pumpWidget(
      _wrapApp(
        AdwNowPlayingView(
          controller: controller,
          config: customConfig,
          seekBar: const Text('Custom SeekBar'),
          transportControls: const Text('Custom Transport'),
          volumeButton: const Text('Custom Volume'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Custom SeekBar'), findsOneWidget);
    expect(find.text('Custom Transport'), findsOneWidget);
    expect(find.text('Custom Volume'), findsOneWidget);

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
    'AdwMediaPlayerSheet on Android extends bottom queue panel to bottom edge',
    (tester) async {
      final controller = AdwMediaPlayerController(
        config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
        initialTracks: _makeTracks(),
      );
      addTearDown(controller.dispose);
      controller.setShowQueue(true);

      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 800),
            padding: EdgeInsets.only(bottom: 48.0),
            viewPadding: EdgeInsets.only(bottom: 48.0),
          ),
          child: _wrapApp(
            AdwMediaPlayerSheet(
              controller: controller,
              initialOpen: true,
              config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
              content: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final queueRect = tester.getRect(find.byType(AdwMediaQueuePanel));
      expect(queueRect.bottom, closeTo(800.0 - 48.0, 0.5));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'AdwMediaPlayerSheet supports Android predictive back when pushed in AdwNavigationView',
    (tester) async {
      final controller = AdwMediaPlayerController(
        config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
        initialTracks: _makeTracks(),
      );
      addTearDown(controller.dispose);

      final navController = AdwNavigationViewController();
      addTearDown(navController.dispose);

      bool sheetOpen = false;

      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapApp(
          AdwNavigationView(
            controller: navController,
            initialPage: AdwNavigationPage(
              tag: 'root',
              title: 'Root',
              child: Center(
                child: AdwButton(
                  onPressed: () {
                    navController.push(
                      AdwNavigationPage(
                        tag: 'media',
                        title: 'Media',
                        child: StatefulBuilder(
                          builder: (context, setState) => AdwMediaPlayerSheet(
                            controller: controller,
                            open: sheetOpen,
                            onOpenChanged: (v) => setState(() => sheetOpen = v),
                            config: const AdwMediaPlayerConfig(
                              syncSystemMediaSession: false,
                            ),
                            content: Center(
                              child: AdwButton(
                                onPressed: () =>
                                    setState(() => sheetOpen = true),
                                child: const Text('Expand'),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Media'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Media'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Expand'));
      await tester.pumpAndSettle();
      expect(sheetOpen, isTrue);

      // Simulate Android predictive back gesture via real SystemChannels.backGesture
      final codec = const StandardMethodCodec();
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        codec.encodeMethodCall(
          const MethodCall('startBackGesture', <String, dynamic>{
            'touchOffset': <double>[10.0, 400.0],
            'progress': 0.0,
            'swipeEdge': 0,
          }),
        ),
        (_) {},
      );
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

      expect(sheetOpen, isFalse);
      // Should still be on the media page, not popped!
      expect(find.text('Expand'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
