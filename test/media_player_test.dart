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
  testWidgets('AdwMediaPlayerController syncs metadata and state with AdwMediaSession', (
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

  testWidgets('AdwMediaPlayerBar renders track info and responds to tap and controls', (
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

  testWidgets('AdwNowPlayingView shows empty state, queue panel, and custom slots', (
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
      findsOneWidget,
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

  testWidgets('AdwMediaPlayerSheet expands AdwMediaPlayerBar into AdwNowPlayingView', (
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
}
