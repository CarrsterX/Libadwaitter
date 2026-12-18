import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

/// Valid 1x1 transparent PNG.
final Uint8List _kTestPngBytes = Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

List<AdwImageItem> _makeTestImages() {
  return [
    AdwImageItem(
      id: 'img-1',
      title: 'photo_1.png',
      imageProvider: MemoryImage(_kTestPngBytes),
      fileSizeBytes: _kTestPngBytes.length,
      mimeType: 'image/png',
      width: 1,
      height: 1,
      metadata: const {'Camera': 'TestCam'},
    ),
    AdwImageItem(
      id: 'img-2',
      title: 'photo_2.png',
      imageProvider: MemoryImage(_kTestPngBytes),
      fileSizeBytes: 2048,
      mimeType: 'image/png',
    ),
    AdwImageItem(
      id: 'img-3',
      title: 'photo_3.png',
      imageProvider: MemoryImage(_kTestPngBytes),
    ),
  ];
}

Widget _wrapApp(Widget child) {
  return AdwApplication(
    title: 'Image Viewer Test',
    home: AdwWindow(child: child),
  );
}

void main() {
  testWidgets('AdwImageViewer empty state shows View Images and Open Files', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapApp(
        const AdwImageViewer(
          backend: AdwMemoryImageViewerBackend(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('View Images'), findsOneWidget);
    expect(find.text('Open Files…'), findsOneWidget);
  });

  testWidgets('AdwImageViewer navigates between images and updates title', (
    tester,
  ) async {
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: _makeTestImages(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(AdwImageViewer(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('photo_1.png'), findsAtLeastNWidgets(1));

    controller.nextImage();
    await tester.pumpAndSettle();
    expect(find.text('photo_2.png'), findsAtLeastNWidgets(1));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('photo_1.png'), findsAtLeastNWidgets(1));
  });

  testWidgets('AdwImageViewer zoom and rotation update state and OSD', (
    tester,
  ) async {
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: _makeTestImages(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(AdwImageViewer(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(controller.zoomPercent, 100);

    controller.zoomIn();
    await tester.pumpAndSettle();
    expect(controller.zoomPercent, 125);

    controller.resetZoom();
    await tester.pumpAndSettle();
    expect(controller.zoomPercent, 100);

    controller.rotateClockwise();
    await tester.pumpAndSettle();
    expect(controller.rotationDegrees, 90);

    controller.rotateCounterClockwise();
    await tester.pumpAndSettle();
    expect(controller.rotationDegrees, 0);
  });

  testWidgets('AdwImageViewer toggles properties panel and shows metadata', (
    tester,
  ) async {
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: _makeTestImages(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(AdwImageViewer(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(controller.showProperties, isFalse);

    controller.toggleProperties();
    await tester.pumpAndSettle();

    expect(controller.showProperties, isTrue);
    expect(find.text('1 × 1'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('TestCam'), findsOneWidget);
  });

  testWidgets('AdwImageViewer fullscreen callback and config slots work', (
    tester,
  ) async {
    bool? fullscreenState;
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: _makeTestImages(),
    );
    addTearDown(controller.dispose);

    const config = AdwImageViewerConfig(showCheckerboard: false);
    expect(config.copyWith(maxZoom: 4.0).maxZoom, 4.0);
    expect(
      const AdwImageViewerIcons().copyWith(backIcon: const Text('B')).backIcon,
      isNotNull,
    );

    await tester.pumpWidget(
      _wrapApp(
        AdwImageViewer(
          controller: controller,
          config: config,
          onFullscreenChanged: (v) => fullscreenState = v,
          extraHeaderStartActions: const [Text('StartSlot')],
          extraHeaderEndActions: const [Text('EndSlot')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('StartSlot'), findsOneWidget);
    expect(find.text('EndSlot'), findsOneWidget);

    controller.toggleFullscreen();
    await tester.pumpAndSettle();
    expect(controller.isFullscreen, isTrue);
    expect(fullscreenState, isTrue);
  });

  testWidgets('AdwImageViewer delegates fullscreen to AdwWindowController', (
    tester,
  ) async {
    final fakeWindowController = _FakeWindowController();
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: _makeTestImages(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        title: 'Fullscreen Test',
        home: AdwWindow(
          controller: fakeWindowController,
          child: AdwImageViewer(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.toggleFullscreen();
    await tester.pumpAndSettle();
    expect(fakeWindowController.isFullscreen, isTrue);
    expect(fakeWindowController.fullscreenCalls, [true]);

    controller.toggleFullscreen();
    await tester.pumpAndSettle();
    expect(fakeWindowController.isFullscreen, isFalse);
    expect(fakeWindowController.fullscreenCalls, [true, false]);
  });

  testWidgets('AdwImageViewer swipes horizontally and pans-to-edge when zoomed',
      (
    tester,
  ) async {
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: _makeTestImages(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(AdwImageViewer(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(controller.currentIndex, 0);

    // Swipe left at fit zoom -> advances to next image
    await tester.drag(find.byType(AdwImageCanvas), const Offset(-450, 0));
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 1);

    // Zoom in and drag far left -> pans to edge and hands off to PageView
    controller.setZoom(2.0);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(AdwImageCanvas), const Offset(-900, 0));
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 2);
  });

  testWidgets(
      'AdwImageViewer properties panel adapts desktop right vs mobile bottom', (
    tester,
  ) async {
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: _makeTestImages(),
    )..setShowProperties(true);
    addTearDown(controller.dispose);

    // Desktop width (900) -> side-by-side Row
    await tester.binding.setSurfaceSize(const Size(900, 640));
    await tester.pumpWidget(_wrapApp(AdwImageViewer(controller: controller)));
    await tester.pumpAndSettle();

    final canvasRectDesktop = tester.getRect(find.byType(AdwImageCanvas));
    final panelRectDesktop =
        tester.getRect(find.byType(AdwImagePropertiesPanel));
    expect(
        panelRectDesktop.left, greaterThanOrEqualTo(canvasRectDesktop.right));

    // Mobile width (420) -> stacked Column (properties at bottom)
    await tester.binding.setSurfaceSize(const Size(420, 720));
    await tester.pumpAndSettle();

    final canvasRectMobile = tester.getRect(find.byType(AdwImageCanvas));
    final panelRectMobile =
        tester.getRect(find.byType(AdwImagePropertiesPanel));
    expect(panelRectMobile.top, greaterThanOrEqualTo(canvasRectMobile.bottom));

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('AdwImageViewer diagonal touch drag and narrow zoomed swipe work',
      (
    tester,
  ) async {
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: [
        AdwImageItem(
          id: 'p1',
          title: 'portrait.png',
          imageProvider: MemoryImage(_kTestPngBytes),
          width: 100,
          height: 400,
        ),
        ..._makeTestImages(),
      ],
    );
    addTearDown(controller.dispose);

    await tester.binding.setSurfaceSize(const Size(800, 600));
    await tester.pumpWidget(_wrapApp(AdwImageViewer(controller: controller)));
    await tester.pumpAndSettle();

    // Zoom 1.5x on a 100x400 portrait image inside 800x600:
    // fitted width is 150px -> 150 * 1.5 = 225px < 800px, so horizontal drag
    // must immediately swipe to the next image without getting stuck panning.
    controller.setZoom(1.5);
    await tester.pumpAndSettle();

    // Diagonal touch drag (non-zero dy) must not trigger DragEndDetails assertion.
    await tester.drag(find.byType(AdwImageCanvas), const Offset(-450, 80));
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 1);

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
      'AdwImageViewer preserves per-image zoom and rotation across switches', (
    tester,
  ) async {
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: _makeTestImages(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrapApp(AdwImageViewer(controller: controller)));
    await tester.pumpAndSettle();

    controller.setZoom(2.0);
    controller.rotateClockwise();
    await tester.pumpAndSettle();
    expect(controller.zoomPercent, 200);
    expect(controller.rotationDegrees, 90);

    controller.nextImage();
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 1);
    expect(controller.zoomPercent, 100);
    expect(controller.rotationDegrees, 0);

    controller.previousImage();
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 0);
    expect(controller.zoomPercent, 200);
    expect(controller.rotationDegrees, 90);
  });

  testWidgets('AdwImageViewer responds to touchpad scale, pan-zoom, and scroll',
      (
    tester,
  ) async {
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: _makeTestImages(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrapApp(AdwImageViewer(controller: controller)));
    await tester.pumpAndSettle();

    final center = tester.getCenter(find.byType(AdwImageCanvas));

    // 1. Touchpad PointerScaleEvent zooms in
    tester.binding.handlePointerEvent(
      PointerScaleEvent(position: center, scale: 1.5),
    );
    await tester.pumpAndSettle();
    expect(controller.zoomPercent, 150);

    // 2. Horizontal PointerScrollEvent switches to next image
    tester.binding.handlePointerEvent(
      PointerScrollEvent(
        position: center,
        kind: PointerDeviceKind.trackpad,
        scrollDelta: const Offset(64, 0),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 1);

    // 3. PointerPanZoom pinch-to-zoom updates zoom
    tester.binding.handlePointerEvent(
      PointerPanZoomStartEvent(pointer: 10, position: center),
    );
    tester.binding.handlePointerEvent(
      PointerPanZoomUpdateEvent(
        pointer: 10,
        position: center,
        scale: 2.0,
      ),
    );
    tester.binding.handlePointerEvent(
      PointerPanZoomEndEvent(pointer: 10, position: center),
    );
    await tester.pumpAndSettle();
    expect(controller.zoomPercent, 200);
  });

  testWidgets(
      'AdwImageViewer swipes when margin exists and pans only when exceeding viewport',
      (
    tester,
  ) async {
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: [
        AdwImageItem(
          id: 'small-1',
          title: 'small_1.png',
          imageProvider: MemoryImage(_kTestPngBytes),
          width: 200,
          height: 120,
        ),
        ..._makeTestImages(),
      ],
    );
    addTearDown(controller.dispose);

    await tester.binding.setSurfaceSize(const Size(800, 600));
    await tester.pumpWidget(_wrapApp(AdwImageViewer(controller: controller)));
    await tester.pumpAndSettle();

    // 1. Small image zoomed 2.0x (400 < 800, horizontal margin exists) ->
    // horizontal swipe immediately switches to next image.
    controller.setZoom(2.0);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(AdwImageCanvas), const Offset(-450, 0));
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 1);

    // Return to small-1 and zoom 5.0x (1000 > 800, maxPanX = 100).
    controller.previousImage();
    await tester.pumpAndSettle();
    controller.setZoom(5.0);
    await tester.pumpAndSettle();

    // Small drag within pan bounds does not switch pages.
    await tester.drag(find.byType(AdwImageCanvas), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 0);

    // Drag past the edge hands off to PageView and switches to next image.
    await tester.drag(find.byType(AdwImageCanvas), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 1);

    // 3. Zoomed-out image (scale = 0.5) immediately swipes to next image.
    controller.setZoom(0.5);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(AdwImageCanvas), const Offset(-450, 0));
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 2);

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
      'AdwImageCanvas composes AdwCarousel(allowLongSwipes: false) and AdwZoomView',
      (
    tester,
  ) async {
    final controller = AdwImageViewerController(
      backend: const AdwMemoryImageViewerBackend(),
      initialImages: _makeTestImages(),
    );
    addTearDown(controller.dispose);

    await tester.binding.setSurfaceSize(const Size(800, 600));
    await tester.pumpWidget(_wrapApp(AdwImageViewer(controller: controller)));
    await tester.pumpAndSettle();

    final carousel = tester.widget<AdwCarousel>(find.byType(AdwCarousel));
    expect(carousel.allowLongSwipes, isFalse);
    expect(find.byType(AdwZoomView), findsAtLeastNWidgets(1));

    // Fast fling from index 0 must advance by at most 1 page (to index 1, not 2).
    await tester.fling(
        find.byType(AdwImageCanvas), const Offset(-600, 0), 3000);
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 1);

    await tester.binding.setSurfaceSize(null);
  });
}

class _FakeWindowController extends AdwWindowController {
  final List<bool> fullscreenCalls = [];
  bool _isFullscreen = false;

  @override
  bool get isActive => true;

  @override
  bool get isMaximized => false;

  @override
  Listenable get windowStateListenable => Listenable.merge(const []);

  @override
  ValueNotifier<bool> get activeListenable => _activeNotifier;
  final ValueNotifier<bool> _activeNotifier = ValueNotifier<bool>(true);

  @override
  bool get isFullscreen => _isFullscreen;

  @override
  void setFullscreen(bool fullscreen) {
    _isFullscreen = fullscreen;
    fullscreenCalls.add(fullscreen);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
