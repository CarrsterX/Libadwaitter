import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

Widget _wrapApp(Widget child) {
  return AdwApplication(
    title: 'TextEditor Test',
    home: AdwToastOverlay(child: child),
  );
}

void main() {
  testWidgets(
      'AdwTextEditorView renders with AdwMemoryTextEditorBackend and exposes scope',
      (tester) async {
    final backend = AdwMemoryTextEditorBackend();
    AdwTextEditorScope? capturedScope;

    await tester.pumpWidget(
      _wrapApp(
        AdwTextEditorView(
          backend: backend,
          initialTitle: 'Notes.txt',
          initialContent: 'Hello Adwaita',
          headerBar: Builder(
            builder: (context) {
              capturedScope = AdwTextEditorScope.of(context);
              return const AdwTextEditorHeaderBar();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(capturedScope, isNotNull);
    expect(find.text('Notes.txt'), findsOneWidget);
    expect(find.textContaining('Ln 1, Col'), findsOneWidget);
  });

  testWidgets(
      'AdwTextEditorController tracks modified state and saves to backend',
      (tester) async {
    final backend = AdwMemoryTextEditorBackend(
      nextSavePath: '/memory/Saved.txt',
    );
    final controller = AdwTextEditorController(backend: backend);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(
        AdwTextEditorView(
          controller: controller,
          initialTitle: 'Draft',
          initialContent: 'Initial',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tab = controller.activeTab!;
    expect(tab.isModified, isFalse);

    tab.textController.text = 'Updated content';
    await tester.pump();

    expect(tab.isModified, isTrue);
    expect(tab.displayTitle, '• Draft');

    final saved = await controller.saveActiveDocument();
    await tester.pump();

    expect(saved, isTrue);
    expect(tab.isModified, isFalse);
    expect(tab.title, 'Saved.txt');
    expect(backend.files['/memory/Saved.txt'], 'Updated content');
  });

  testWidgets('AdwTextEditorController Find & Replace updates matches and text',
      (tester) async {
    final backend = AdwMemoryTextEditorBackend();
    final controller = AdwTextEditorController(backend: backend);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(
        AdwTextEditorView(
          controller: controller,
          initialContent: 'alpha beta alpha gamma',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tab = controller.activeTab!;
    tab.openFind(withReplace: true);
    tab.setSearchQuery('alpha');
    await tester.pump();

    expect(tab.searchMatches.length, 2);
    expect(tab.activeMatchIndex, 0);

    tab.setReplaceQuery('omega');
    tab.replaceCurrent();
    await tester.pump();

    expect(tab.textController.text, 'omega beta alpha gamma');
    expect(tab.searchMatches.length, 1);

    tab.replaceAll();
    await tester.pump();

    expect(tab.textController.text, 'omega beta omega gamma');
    expect(tab.searchMatches, isEmpty);
  });

  testWidgets(
      'Closing modified tab shows unsaved changes dialog and discard closes it',
      (tester) async {
    final backend = AdwMemoryTextEditorBackend();
    final controller = AdwTextEditorController(backend: backend);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(
        AdwTextEditorView(
          controller: controller,
          initialTitle: 'First.txt',
          initialContent: 'One',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final second = controller.newDocument(
      title: 'Second.txt',
      initialContent: 'Two',
    );
    await tester.pumpAndSettle();

    second.textController.text = 'Two edited';
    await tester.pump();
    expect(controller.tabs.length, 2);

    // Trigger close on the active tab via AdwTabViewController.closePage
    controller.tabController.closePage(controller.tabController.selectedPage!);
    await tester.pumpAndSettle();

    expect(find.text('Save Changes?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(controller.tabs.length, 1);
    expect(controller.activeTab!.title, 'First.txt');
  });

  testWidgets('AdwTextEditorController toggles zoom and view options',
      (tester) async {
    final backend = AdwMemoryTextEditorBackend();
    final controller = AdwTextEditorController(backend: backend);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(
        AdwTextEditorView(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.zoomPercent.value, 100);
    controller.zoomIn();
    expect(controller.zoomPercent.value, 110);
    controller.zoomOut();
    expect(controller.zoomPercent.value, 100);

    expect(controller.showLineNumbers, isTrue);
    controller.toggleLineNumbers();
    expect(controller.showLineNumbers, isFalse);

    expect(controller.wordWrap, isTrue);
    controller.toggleWordWrap();
    expect(controller.wordWrap, isFalse);

    expect(controller.showRightMargin, isFalse);
    controller.toggleRightMargin();
    expect(controller.showRightMargin, isTrue);
  });

  testWidgets(
      'Opening search bar does not StackOverflow and supports bottom/top placement + tab overview',
      (tester) async {
    final backend = AdwMemoryTextEditorBackend();
    final controller = AdwTextEditorController(backend: backend);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(
        AdwTextEditorView(
          controller: controller,
          initialContent: 'hello world hello',
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.activeTab!.openFind();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AdwTextEditorFindBar), findsOneWidget);

    controller.showAllTabs();
    await tester.pumpAndSettle();
    expect(controller.overviewOpen.value, isTrue);
  });

  testWidgets(
      'Opening a file always creates a new tab without overwriting existing tab',
      (tester) async {
    final backend = AdwMemoryTextEditorBackend(
      initialFiles: {'/memory/opened.txt': 'Opened body'},
    );
    final controller = AdwTextEditorController(backend: backend);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(
        AdwTextEditorView(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.tabs.length, 1);
    await controller.openFileFromPath('/memory/opened.txt');
    await tester.pumpAndSettle();

    expect(controller.tabs.length, 2);
    expect(controller.activeTab!.title, 'opened.txt');
  });

  testWidgets('AdwTextEditorView supports parent-to-atom customization',
      (WidgetTester tester) async {
    final config = const AdwTextEditorConfig().copyWith(
      icons: const AdwTextEditorIcons().copyWith(
        menuIcon: const Text('E_MENU'),
      ),
    );
    await tester.pumpWidget(
      _wrapApp(
        AdwTextEditorView(
          backend: AdwMemoryTextEditorBackend(),
          config: config,
          extraHeaderEndActions: const [Text('E_EXTRA')],
          statusBar: const Text('E_STATUS'),
          editorBuilder: (context, tab, defaultEditor) => Column(
            children: [
              const Text('E_EDITOR_WRAP'),
              Expanded(child: defaultEditor),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('E_MENU'), findsOneWidget);
    expect(find.text('E_EXTRA'), findsOneWidget);
    expect(find.text('E_STATUS'), findsOneWidget);
    expect(find.text('E_EDITOR_WRAP'), findsOneWidget);
  });

  testWidgets(
    'Closing the last tab in AdwTextEditorView invokes onClose instead of recreating a tab',
    (WidgetTester tester) async {
      final controller = AdwTextEditorController(
        backend: AdwMemoryTextEditorBackend(),
      );
      addTearDown(controller.dispose);
      bool closed = false;

      await tester.pumpWidget(
        _wrapApp(
          AdwTextEditorView(
            controller: controller,
            onClose: () => closed = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.tabs, hasLength(1));
      controller.tabController.closePage(controller.tabController.pages.first);
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(controller.tabs, isEmpty);
    },
  );
}
