import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';
import 'package:libadwaitter/src/views/files/adw_file_backend_io.dart';

void main() {
  testWidgets(
      'LIB-C2: AdwDropTarget ignores drops when Offstage or in background route',
      (WidgetTester tester) async {
    const channel = MethodChannel('libadwaitter/dnd_offstage_test');
    AdwDragAndDrop.setChannelForTesting(channel);
    addTearDown(AdwDragAndDrop.resetChannelForTesting);

    final visibleDrops = <List<String>>[];
    final hiddenDrops = <List<String>>[];

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: IndexedStack(
            index: 0,
            children: [
              SizedBox.expand(
                child: AdwDropTarget(
                  onDrop: (files, _) => visibleDrops.add(files),
                  child: const Center(child: Text('Tab 1')),
                ),
              ),
              SizedBox.expand(
                child: AdwDropTarget(
                  onDrop: (files, _) => hiddenDrops.add(files),
                  child: const Center(child: Text('Tab 2')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final center = tester.getCenter(find.text('Tab 1'));
    const codec = StandardMethodCodec();
    Future<void> dispatchDrop(String path) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(
          MethodCall('onDropEvent', <String, Object>{
            'type': 'drop',
            'x': center.dx,
            'y': center.dy,
            'files': <String>[path],
          }),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    await dispatchDrop('/tmp/hello.txt');

    expect(visibleDrops, [
      ['/tmp/hello.txt'],
    ]);
    expect(hiddenDrops, isEmpty);

    // Push a covering route; background route's AdwDropTarget must ignore drops.
    final navContext = tester.element(find.text('Tab 1'));
    Navigator.of(navContext).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => const Center(child: Text('Top Route')),
      ),
    );
    await tester.pumpAndSettle();

    await dispatchDrop('/tmp/background.txt');
    expect(visibleDrops, [
      ['/tmp/hello.txt'],
    ]);
    expect(hiddenDrops, isEmpty);
  });

  test(
      'LIB-C13/C14/C15: AdwLocalFileBackend validates names and preserves symlinks',
      () async {
    final tmp = await Directory.systemTemp.createTemp('adw_files_crit_');
    addTearDown(() async {
      if (tmp.existsSync()) {
        await tmp.delete(recursive: true);
      }
    });

    final backend = AdwLocalFileBackend();
    final fileA = File('${tmp.path}/a.txt')..writeAsStringSync('alpha');
    final fileB = File('${tmp.path}/b.txt')..writeAsStringSync('beta');

    // LIB-C14: reject '.', '..', slashes, and silent overwrite of existing file.
    await expectLater(
      backend.renameEntry(fileA.path, '.'),
      throwsArgumentError,
    );
    await expectLater(
      backend.renameEntry(fileA.path, '..'),
      throwsArgumentError,
    );
    await expectLater(
      backend.renameEntry(fileA.path, '../escape.txt'),
      throwsArgumentError,
    );
    await expectLater(
      backend.renameEntry(fileA.path, 'b.txt'),
      throwsA(isA<FileSystemException>()),
    );
    expect(fileB.readAsStringSync(), 'beta');
    await expectLater(
      backend.createFolder(tmp.path, '..'),
      throwsArgumentError,
    );

    // LIB-C13: importExternalPaths preserves symlinks inside directories.
    if (!Platform.isWindows) {
      final srcDir = Directory('${tmp.path}/src_dir')..createSync();
      File('${srcDir.path}/real.txt').writeAsStringSync('ok');
      Link('${srcDir.path}/sym.txt').createSync('real.txt');

      final dstDir = Directory('${tmp.path}/dst_dir')..createSync();
      final count =
          await backend.importExternalPaths([srcDir.path], dstDir.path);
      expect(count, 1);

      final copiedLink = Link('${dstDir.path}/src_dir/sym.txt');
      expect(
        FileSystemEntity.typeSync(copiedLink.path, followLinks: false),
        FileSystemEntityType.link,
      );
      expect(copiedLink.targetSync(), 'real.txt');

      // LIB-C15: deleteEntry uses followLinks: false for symlinks even if
      // entry.isSymlink is false.
      await backend.deleteEntry(
        AdwFileEntry(
          name: 'sym.txt',
          path: copiedLink.path,
          isDirectory: false,
          isSymlink: false,
        ),
      );
      expect(
        FileSystemEntity.typeSync(copiedLink.path, followLinks: false),
        FileSystemEntityType.notFound,
      );
      expect(File('${dstDir.path}/src_dir/real.txt').existsSync(), isTrue);
    }
  });

  testWidgets(
      'LIB-C16: Closing tabs disposes AdwFileTabState and cancels watchers',
      (WidgetTester tester) async {
    final backend = createVirtualBackend();
    final ctrl = AdwFileViewController(
      backend: backend,
      storageProvider: AdwMemoryStorageProvider(),
      initialPath: backend.homePath,
    );
    addTearDown(ctrl.dispose);

    ctrl.openNewTab(backend.homePath);
    expect(ctrl.tabController.nPages, 2);
    final closingPage = ctrl.tabController.pages.last;
    final closingTab = closingPage.userData as AdwFileTabState;
    expect(closingTab.isDisposed, isFalse);

    ctrl.tabController.closePage(closingPage);
    await tester.pump();

    expect(closingTab.watchSub, isNull);
    expect(closingTab.isDisposed, isTrue);
  });

  testWidgets('LIB-C17: Rotating image does not throw setState during build',
      (WidgetTester tester) async {
    final controller = AdwImageViewerController(
      initialImages: [
        AdwImageItem(
          id: 'img-1',
          title: 'Test.png',
          imageProvider: MemoryImage(_kTransparentPng),
        ),
      ],
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwImageViewer(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.rotateClockwise();
    await tester.pumpAndSettle();
    expect(controller.quarterTurns, 1);

    controller.rotateCounterClockwise();
    await tester.pumpAndSettle();
    expect(controller.quarterTurns, 0);
    expect(tester.takeException(), isNull);
  });

  test(
      'LIB-C18: AdwMediaPlayerController guards post-dispose and preserves caller backend',
      () async {
    final backend = _SpyMediaBackend();
    final ctrl = AdwMediaPlayerController(
      backend: backend,
      config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
      initialTracks: const [
        AdwMediaTrack(
          id: 't1',
          title: 'Track 1',
          artist: 'Artist',
          duration: Duration(seconds: 30),
        ),
      ],
    );

    final playFuture = ctrl.play();
    ctrl.dispose();
    await playFuture;

    // Caller-owned backend must NOT be disposed by controller.dispose().
    expect(backend.disposed, isFalse);
    backend.dispose();
  });

  testWidgets(
      'LIB-C20: AdwConsoleView closes last tab with internal controller without Null check or UAD crash',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const AdwApplication(
        home: AdwWindow(
          child: AdwConsoleView(
            config: AdwConsoleConfig(autoStart: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tabView = tester.widget<AdwTabView>(find.byType(AdwTabView));
    final firstPage = tabView.controller.pages.first;
    tabView.controller.closePage(firstPage);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(tabView.controller.pages, isNotEmpty);
  });

  testWidgets(
      'LIB-C22: AdwTextEditorView keeps AdwTabOverview enabled with external controller',
      (WidgetTester tester) async {
    final controller = AdwTextEditorController(
      backend: AdwMemoryTextEditorBackend(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwTextEditorView(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AdwTabOverview), findsOneWidget);
  });

  testWidgets(
      'LIB-C23: Switching documents in AdwDocumentView after scroll does not throw setState during build',
      (WidgetTester tester) async {
    final longMarkdown =
        List.generate(80, (i) => '## Section $i\n\nParagraph $i\n').join('\n');
    final controller = AdwDocumentViewController(
      initialDocuments: [
        AdwDocumentItem(id: 'd1', title: 'Doc 1', content: longMarkdown),
        const AdwDocumentItem(
            id: 'd2', title: 'Doc 2', content: '# Second Doc\n\nBody'),
      ],
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwDocumentView(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(
        find.byType(SingleChildScrollView).first, const Offset(0, -300));
    await tester.pumpAndSettle();

    controller.selectDocument(1);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(controller.currentDocument?.id, 'd2');
  });
}

class _SpyMediaBackend implements AdwMediaPlayerBackend {
  final _pos = StreamController<Duration>.broadcast();
  final _done = StreamController<void>.broadcast();
  bool disposed = false;

  @override
  Stream<Duration> get positionStream => _pos.stream;

  @override
  Stream<void> get completedStream => _done.stream;

  @override
  Future<void> loadTrack(AdwMediaTrack track) async {}

  @override
  Future<void> play() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setRate(double rate) async {}

  @override
  Future<void> dispose() async {
    disposed = true;
    await _pos.close();
    await _done.close();
  }
}

final Uint8List _kTransparentPng = Uint8List.fromList(const <int>[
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
