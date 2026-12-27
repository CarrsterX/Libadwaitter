import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

class _SlowSaveTextBackend implements AdwTextEditorBackend {
  final Completer<String?> saveCompleter = Completer<String?>();
  String? lastSavedContent;
  String? lastExistingPath;

  @override
  Future<AdwTextDocumentData?> openDocument({String? title}) async => null;

  @override
  Future<AdwTextDocumentData> readPath(String path) async =>
      AdwTextDocumentData(path: path, title: 'doc.txt', content: '');

  @override
  Future<String?> saveDocument({
    required String content,
    String? existingPath,
    required String suggestedName,
  }) {
    lastSavedContent = content;
    lastExistingPath = existingPath;
    return saveCompleter.future;
  }

  @override
  Future<String?> saveDocumentAs({
    required String content,
    required String suggestedName,
  }) =>
      saveCompleter.future;
}

class _FakePty implements AdwPty {
  final StreamController<String> _output = StreamController<String>.broadcast();
  final Completer<int> _exit = Completer<int>();
  bool killed = false;

  @override
  bool get isNativePty => true;

  @override
  Stream<String> get output => _output.stream;

  @override
  Future<int> get exitCode => _exit.future;

  @override
  Future<void> write(String data) async {}

  @override
  Future<void> resize(int cols, int rows) async {}

  @override
  Future<void> kill() async {
    killed = true;
    if (!_exit.isCompleted) _exit.complete(0);
    if (!_output.isClosed) await _output.close();
  }
}

void main() {
  group('LIB-H3 portal helpers', () {
    test('displayFileName strips trailing slashes and portal cache prefixes',
        () {
      expect(AdwPortal.displayFileName('/home/user/Documents/'), 'Documents');
      expect(AdwPortal.displayFileName('/'), '/');
      expect(
        AdwPortal.displayFileName('/cache/adw_portal_12345_notes.md'),
        'notes.md',
      );
    });
  });

  group('LIB-H32 AdwMemoryFileBackend nested subtrees', () {
    test(
        'createFolder inside empty pre-seeded folder and rewrite on rename/move',
        () async {
      final backend = createAdwMemoryFileBackend();
      await backend.createFolder('/home/user/Desktop', 'Project');
      await backend.createFolder('/home/user/Desktop/Project', 'Sub');
      await backend.createTextFile(
        '/home/user/Desktop/Project/Sub',
        'notes.txt',
        'hello',
      );

      await backend.renameEntry('/home/user/Desktop/Project', 'Renamed');
      final renamedSub =
          await backend.listDirectory('/home/user/Desktop/Renamed/Sub');
      expect(renamedSub.map((e) => e.path), [
        '/home/user/Desktop/Renamed/Sub/notes.txt',
      ]);

      final moved = await backend.movePaths(
        ['/home/user/Desktop/Renamed'],
        '/home/user/Documents',
      );
      expect(moved, 1);
      final movedSub =
          await backend.listDirectory('/home/user/Documents/Renamed/Sub');
      expect(movedSub.map((e) => e.path), [
        '/home/user/Documents/Renamed/Sub/notes.txt',
      ]);

      await backend.deleteEntry(
        const AdwFileEntry(
          path: '/home/user/Documents/Renamed',
          name: 'Renamed',
          isDirectory: true,
        ),
      );
      expect(
        await backend.directoryExists('/home/user/Documents/Renamed/Sub'),
        isFalse,
      );
    });
  });

  group('LIB-H33 & LIB-M11 AdwImageViewerController & config', () {
    test('removeImageAt keeps active image when removing preceding item', () {
      final imgBytes = Uint8List.fromList(const [0]);
      final items = [
        AdwImageItem(
          id: 'a',
          title: 'A',
          imageProvider: MemoryImage(imgBytes),
        ),
        AdwImageItem(
          id: 'b',
          title: 'B',
          imageProvider: MemoryImage(imgBytes),
        ),
        AdwImageItem(
          id: 'c',
          title: 'C',
          imageProvider: MemoryImage(imgBytes),
        ),
      ];
      final ctrl = AdwImageViewerController(
        initialImages: items,
        initialIndex: 2,
      );
      addTearDown(ctrl.dispose);

      ctrl.removeImageAt(0);
      expect(ctrl.currentIndex, 1);
      expect(ctrl.currentImage?.id, 'c');
    });

    test('AdwImageViewerConfig.copyWith preserves labels', () {
      const customLabels = AdwImageViewerLabels(defaultTitle: 'Photos');
      const base = AdwImageViewerConfig(labels: customLabels);
      final copied = base.copyWith(showCheckerboard: false);
      expect(copied.labels.defaultTitle, 'Photos');
    });
  });

  group('LIB-H34 & LIB-L4 AdwMediaPlayerController', () {
    test('single-track shuffle does not report hasNext and stops cleanly',
        () async {
      final ctrl = AdwMediaPlayerController(
        config: const AdwMediaPlayerConfig(syncSystemMediaSession: false),
        initialTracks: const [
          AdwMediaTrack(
            id: 't1',
            title: 'Track 1',
            duration: Duration(seconds: 2),
          ),
        ],
      );
      addTearDown(ctrl.dispose);

      await ctrl.toggleShuffle();
      expect(ctrl.shuffle, isTrue);
      expect(ctrl.hasNext, isFalse);

      await ctrl.setRate(double.infinity);
      await ctrl.setRate(double.nan);
      expect(ctrl.rate, 1.0);

      await ctrl.play();
      expect(ctrl.isPlaying, isTrue);
      await ctrl.selectTrack(0, autoPlay: false);
      expect(ctrl.isPlaying, isFalse);
    });
  });

  group('LIB-H35 & LIB-M12 AdwConsoleController', () {
    test('concurrent startSession kills superseded PTY and restores callback',
        () async {
      final term = AdwTerminalController();
      addTearDown(term.dispose);
      var prevCalled = false;
      term.onCommandFinished = (_) => prevCalled = true;

      final firstCompleter = Completer<AdwPty?>();
      final secondCompleter = Completer<AdwPty?>();
      var calls = 0;

      final ctrl = AdwConsoleController(
        terminalController: term,
        initialProfile: const AdwShellProfile(
          id: 'sh',
          label: 'sh',
          executable: '/bin/sh',
        ),
        config: const AdwConsoleConfig(
          autoStart: false,
          useEmulatedFallback: false,
        ),
        profileLoader: () async => const [
          AdwShellProfile(id: 'sh', label: 'sh', executable: '/bin/sh'),
        ],
        ptyStarter: (_, {required cols, required rows}) {
          calls++;
          return calls == 1 ? firstCompleter.future : secondCompleter.future;
        },
      );

      final f1 = ctrl.startSession(emulated: false);
      final f2 = ctrl.startSession(emulated: false);
      final pty1 = _FakePty();
      final pty2 = _FakePty();
      firstCompleter.complete(pty1);
      secondCompleter.complete(pty2);
      await Future.wait([f1, f2]);

      expect(pty1.killed, isTrue);
      expect(pty2.killed, isFalse);

      ctrl.dispose();
      term.onCommandFinished?.call(0);
      expect(prevCalled, isTrue);
    });

    test('AdwConsoleConfig.copyWith preserves enableTabs and labels', () {
      const cfg = AdwConsoleConfig(
        enableTabs: false,
        labels: AdwConsoleLabels(defaultTitle: 'Terminal'),
      );
      final copied = cfg.copyWith(baseFontSize: 16.0);
      expect(copied.enableTabs, isFalse);
      expect(copied.labels.defaultTitle, 'Terminal');
    });
  });

  group('LIB-H36 & LIB-M12 AdwTextEditorController', () {
    test('saveTab snapshots content so concurrent edits remain modified',
        () async {
      final backend = _SlowSaveTextBackend();
      final ctrl = AdwTextEditorController(backend: backend);
      addTearDown(ctrl.dispose);

      final tab = ctrl.newDocument(
        title: 'notes.txt',
        filePath: 'content://com.example.provider/document/42',
        subtitle: 'Device Storage',
        initialContent: 'v1',
      );
      tab.textController.text = 'v2';

      final saveFuture = ctrl.saveTab(tab);
      tab.textController.text = 'v3-typed-during-save';
      backend.saveCompleter
          .complete('content://com.example.provider/document/42');
      final ok = await saveFuture;

      expect(ok, isTrue);
      expect(backend.lastSavedContent, 'v2');
      expect(tab.savedContent, 'v2');
      expect(tab.isModified, isTrue);
      expect(tab.title, 'notes.txt');
      expect(tab.subtitle, 'Device Storage');
    });

    test('Unicode İ case-insensitive search does not throw RangeError', () {
      final tab = AdwTextDocumentTab(
        id: 'doc1',
        title: 'turkish.txt',
        initialContent: 'İSTANBUL and istanbul',
      );
      addTearDown(tab.dispose);

      expect(() => tab.setSearchQuery('istanbul'), returnsNormally);
      expect(tab.searchMatches, isNotEmpty);
      expect(
        tab.searchMatches.every(
          (m) => m.start >= 0 && m.end <= tab.textController.text.length,
        ),
        isTrue,
      );
    });
  });

  group('LIB-H38, LIB-H39 & LIB-M12 AdwDocumentViewController', () {
    test('ignores # comments in fenced code blocks and handles Unicode İ', () {
      final ctrl = AdwDocumentViewController(
        initialDocuments: const [
          AdwDocumentItem(
            id: 'd1',
            title: 'Guide',
            content: '# Intro\n'
                '```bash\n'
                '# not a heading\n'
                'echo İSTANBUL\n'
                '```\n'
                '## Real Section\n'
                'Match target here.\n',
          ),
        ],
      );
      addTearDown(ctrl.dispose);

      ctrl.setSearchQuery('target');
      expect(ctrl.matchCount, 1);
      expect(ctrl.searchMatches.single.headingTitle, 'Real Section');

      expect(() => ctrl.setSearchQuery('istanbul'), returnsNormally);
    });

    test(
        'addDocument(select: false) updates headings when replacing active doc',
        () {
      final ctrl = AdwDocumentViewController(
        initialDocuments: const [
          AdwDocumentItem(
            id: 'd1',
            title: 'Doc',
            content: '# Old Heading\nBody',
          ),
        ],
      );
      addTearDown(ctrl.dispose);

      expect(ctrl.headings.single.title, 'Old Heading');
      ctrl.addDocument(
        const AdwDocumentItem(
          id: 'd1',
          title: 'Doc',
          content: '# New Heading\nBody',
        ),
        select: false,
      );
      expect(ctrl.headings.single.title, 'New Heading');
    });

    testWidgets('AdwDocumentSidebar handles duplicate heading IDs safely',
        (tester) async {
      final ctrl = AdwDocumentViewController(
        initialDocuments: const [
          AdwDocumentItem(
            id: 'd1',
            title: 'Dup',
            content: 'Body',
            outline: [
              AdwMarkdownHeading(
                id: 'same',
                title: 'First',
                level: 1,
                blockIndex: 0,
              ),
              AdwMarkdownHeading(
                id: 'same',
                title: 'Second',
                level: 2,
                blockIndex: 1,
              ),
            ],
          ),
        ],
      );
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        AdwTheme(
          data: AdwThemeData.light(),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: AdwDocumentSidebar(controller: ctrl),
          ),
        ),
      );
      expect(find.text('First'), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
    });
  });
}
