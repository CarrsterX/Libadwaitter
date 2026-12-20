import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

Widget _wrapApp(Widget child) {
  return AdwApplication(
    title: 'Document View Test',
    home: AdwWindow(child: child),
  );
}

List<AdwDocumentItem> _makeDocs() {
  return const [
    AdwDocumentItem(
      id: 'getting-started',
      title: 'Getting Started',
      subtitle: 'Guide',
      content: '''
# Getting Started

Welcome to **Libadwaitter** documentation.

## Installation

Add `libadwaitter` to your `pubspec.yaml`.

> [!TIP]
> Use `AdwTheme.of(context)` for automatic light/dark colors.
''',
    ),
    AdwDocumentItem(
      id: 'api-reference',
      title: 'API Reference',
      subtitle: 'Docs',
      content: '''
# API Reference

## AdwDocumentView

Renders Markdown with an outline sidebar.
''',
    ),
  ];
}

void main() {
  test('AdwDocumentViewController manages docs, headings, search, and zoom',
      () async {
    final backend = AdwMemoryDocumentBackend(
      initialFiles: {'/docs/readme.md': '# Readme\n\nHello world'},
      nextOpenPath: '/docs/readme.md',
    );
    final controller = AdwDocumentViewController(
      backend: backend,
      initialDocuments: _makeDocs(),
    );
    addTearDown(controller.dispose);

    expect(controller.currentDocument?.id, 'getting-started');
    expect(controller.headings.length, 2);
    expect(controller.headings[1].id, 'installation');

    controller.setSearchQuery('libadwaitter');
    expect(controller.matchCount, 2);

    controller.zoomIn();
    expect(controller.textScale, closeTo(1.1, 0.001));
    controller.resetZoom();
    expect(controller.textScale, 1.0);

    controller.selectDocument(1);
    expect(controller.currentDocument?.id, 'api-reference');
    expect(controller.headings[1].id, 'adwdocumentview');

    final opened = await controller.openDocumentWithBackend();
    expect(opened?.title, 'readme.md');
    expect(controller.documents.length, 3);
    expect(controller.currentDocument?.title, 'readme.md');
  });

  testWidgets(
      'AdwDocumentView renders empty state, sidebar, TOC, and search bar', (
    tester,
  ) async {
    await tester.pumpWidget(_wrapApp(const AdwDocumentView()));
    await tester.pumpAndSettle();
    expect(find.text('No Document Open'), findsOneWidget);

    final controller = AdwDocumentViewController(initialDocuments: _makeDocs());
    addTearDown(controller.dispose);

    await tester.binding.setSurfaceSize(const Size(1000, 700));
    await tester.pumpWidget(
      _wrapApp(AdwDocumentView(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('On This Page'), findsOneWidget);
    expect(find.text('Installation'), findsWidgets);

    // Switch document from sidebar
    await tester.tap(find.text('API Reference').first);
    await tester.pumpAndSettle();
    expect(controller.currentIndex, 1);

    // Open search with Ctrl+F
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(controller.searchOpen, isTrue);
    expect(tester.widget<AdwSearchBar>(find.byType(AdwSearchBar)).revealed,
        isTrue);

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('AdwDocumentSidebar standalone and custom labels/slots', (
    tester,
  ) async {
    final controller = AdwDocumentViewController(initialDocuments: _makeDocs());
    addTearDown(controller.dispose);

    const customConfig = AdwDocumentViewConfig(
      labels: AdwDocumentViewLabels(
        documentsTitle: 'Documentos',
        outlineTitle: 'En esta página',
      ),
    );

    await tester.pumpWidget(
      _wrapApp(
        AdwDocumentSidebar(
          controller: controller,
          config: customConfig,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Documentos'), findsOneWidget);
    expect(find.text('En esta página'), findsOneWidget);

    controller.setSearchOpen(true);
    controller.setSearchQuery('libadwaitter');
    await tester.pumpAndSettle();

    expect(find.text('Search Results'), findsOneWidget);
    expect(find.text('Documentos'), findsNothing);
    expect(find.text('En esta página'), findsNothing);
    expect(controller.searchMatches, isNotEmpty);
    for (final m in controller.searchMatches) {
      expect(m.snippet.contains('#'), isFalse);
      expect(m.snippet.contains('*'), isFalse);
    }

    controller.setSearchOpen(false);
    await tester.pumpAndSettle();

    expect(find.text('Search Results'), findsNothing);
    expect(find.text('Documentos'), findsOneWidget);
  });

  testWidgets('Non-markdown files trigger AdwToast fallback without adding doc',
      (
    tester,
  ) async {
    final backend = AdwMemoryDocumentBackend(
      initialFiles: {'/docs/sample.pdf': '%PDF-1.4'},
      nextOpenPath: '/docs/sample.pdf',
    );
    String? toasted;
    final controller = AdwDocumentViewController(backend: backend)
      ..onToast = (msg) => toasted = msg;
    addTearDown(controller.dispose);

    final result = await controller.openDocumentWithBackend();
    expect(result, isNull);
    expect(controller.documents, isEmpty);
    expect(toasted, 'Only Markdown (.md) files are supported');

    // Inside AdwDocumentView, opening a non-markdown file shows AdwToast
    backend.nextOpenPath = '/docs/sample.pdf';
    await tester.pumpWidget(
      _wrapApp(AdwDocumentView(controller: controller)),
    );
    await tester.pumpAndSettle();

    await controller.openDocumentWithBackend();
    await tester.pump();
    expect(
        find.text('Only Markdown (.md) files are supported'), findsOneWidget);
  });

  testWidgets('AdwDocumentSidebar switches between Contents and Pages modes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    int? tappedPageIndex;
    final controller = AdwDocumentViewController(
      initialDocuments: const [
        AdwDocumentItem(
          id: 'guide',
          title: 'Guide',
          content: '# Intro\n\n## Setup\n\nDetails',
          pages: [
            AdwDocumentPage(pageNumber: 1, label: 'Cover'),
            AdwDocumentPage(pageNumber: 2, label: 'Setup', headingId: 'setup'),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapApp(
        AdwDocumentView(
          controller: controller,
          onSelectPage: (index) => tappedPageIndex = index,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.sidebarMode, AdwDocumentSidebarMode.contents);
    expect(find.bySemanticsLabel('Contents'), findsOneWidget);
    expect(find.bySemanticsLabel('Pages'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Pages'));
    await tester.pumpAndSettle();

    expect(controller.sidebarMode, AdwDocumentSidebarMode.pages);
    expect(find.text('1. Cover'), findsOneWidget);
    expect(find.text('2. Setup'), findsOneWidget);

    await tester.tap(find.text('2. Setup'));
    await tester.pumpAndSettle();

    expect(controller.currentPageIndex, 1);
    expect(tappedPageIndex, 1);
  });

  testWidgets(
    'AdwDocumentView renders paginated visual documents with AdwDocumentPageCanvas and external outline',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = AdwDocumentViewController(
        initialDocuments: const [
          AdwDocumentItem(
            id: 'manual.pdf',
            title: 'User Manual',
            outline: [
              AdwMarkdownHeading(
                id: 'intro',
                title: 'Introduction',
                level: 1,
                blockIndex: 0,
              ),
            ],
            pages: [
              AdwDocumentPage(
                pageNumber: 1,
                label: 'Cover',
                content: Center(child: Text('PDF Page 1 Content')),
              ),
              AdwDocumentPage(
                pageNumber: 2,
                label: 'Chapter 1',
                content: Center(child: Text('PDF Page 2 Content')),
              ),
            ],
          ),
        ],
      );

      await tester
          .pumpWidget(_wrapApp(AdwDocumentView(controller: controller)));
      await tester.pumpAndSettle();

      expect(find.byType(AdwDocumentPageCanvas), findsOneWidget);
      expect(find.byType(AdwZoomView), findsOneWidget);
      expect(find.text('PDF Page 1 Content'), findsOneWidget);
      expect(find.text('Introduction'), findsOneWidget);

      controller.nextPage();
      await tester.pumpAndSettle();
      expect(find.text('PDF Page 2 Content'), findsOneWidget);

      controller.previousPage();
      await tester.pumpAndSettle();
      expect(find.text('PDF Page 1 Content'), findsOneWidget);
    },
  );

  testWidgets(
    'AdwDocumentView synchronizes activeHeadingId and currentPageIndex on scroll',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final filler =
          List.filled(20, 'Paragraph line for scrolling.').join('\n\n');
      final controller = AdwDocumentViewController(
        initialDocuments: [
          AdwDocumentItem(
            id: 'scroll-doc',
            title: 'Scroll Doc',
            content:
                '# Intro\n\n$filler\n\n## Middle\n\n$filler\n\n## End\n\n$filler',
          ),
        ],
      );

      await tester
          .pumpWidget(_wrapApp(AdwDocumentView(controller: controller)));
      await tester.pumpAndSettle();

      expect(controller.activeHeadingId, 'intro');
      expect(controller.currentPageIndex, 0);

      final scrollable = find.descendant(
        of: find.byType(AdwDocumentView),
        matching: find.byType(SingleChildScrollView),
      );
      await tester.drag(scrollable.last, const Offset(0, -1200));
      await tester.pumpAndSettle();

      expect(controller.activeHeadingId, isNot('intro'));
      expect(controller.currentPageIndex, greaterThan(0));

      await tester.drag(scrollable.last, const Offset(0, 2000));
      await tester.pumpAndSettle();

      expect(controller.activeHeadingId, 'intro');
      expect(controller.currentPageIndex, 0);
    },
  );

  testWidgets(
    'AdwDocumentSidebar autoScrollSidebarToActive aligns active item into view when enabled',
    (tester) async {
      final manyHeadings = List.generate(
        30,
        (i) => AdwMarkdownHeading(
          id: 'h-$i',
          title: 'Section $i',
          level: 2,
          blockIndex: i,
        ),
      );
      final manyPages = List.generate(
        20,
        (i) => AdwDocumentPage(pageNumber: i + 1, label: 'Page ${i + 1}'),
      );
      final controller = AdwDocumentViewController(
        initialDocuments: [
          AdwDocumentItem(
            id: 'long-doc',
            title: 'Long Doc',
            outline: manyHeadings,
            pages: manyPages,
          ),
        ],
      );
      addTearDown(controller.dispose);

      // Enabled (default): scrolling to a far heading scrolls the sidebar.
      await tester.pumpWidget(
        _wrapApp(
          SizedBox(
            width: 260,
            height: 240,
            child: AdwDocumentSidebar(
              controller: controller,
              config: const AdwDocumentViewConfig(
                autoScrollSidebarToActive: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.setActiveHeading('h-25');
      await tester.pumpAndSettle();

      final listView = tester.widget<ListView>(find.byType(ListView));
      expect(listView.controller!.offset, greaterThan(0.0));

      // Disabled: changing active heading leaves sidebar scroll at 0.0.
      final controller2 = AdwDocumentViewController(
        initialDocuments: [
          AdwDocumentItem(
            id: 'long-doc-2',
            title: 'Long Doc 2',
            outline: manyHeadings,
            pages: manyPages,
          ),
        ],
      );
      addTearDown(controller2.dispose);

      await tester.pumpWidget(
        _wrapApp(
          SizedBox(
            width: 260,
            height: 240,
            child: AdwDocumentSidebar(
              key: const ValueKey('disabled'),
              controller: controller2,
              config: const AdwDocumentViewConfig(
                autoScrollSidebarToActive: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller2.setActiveHeading('h-25');
      await tester.pumpAndSettle();

      final listView2 = tester.widget<ListView>(find.byType(ListView));
      expect(listView2.controller!.offset, 0.0);
    },
  );

  testWidgets(
    'AdwDocumentView mobile sidebar header toggle buttons respond to taps on Android',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = AdwDocumentViewController(
        initialDocuments: [
          AdwDocumentItem(
            id: 'mobile-doc',
            title: 'Mobile Doc',
            content: '# Section A\n\nHello\n\n## Section B\n\nWorld',
            pages: const [
              AdwDocumentPage(pageNumber: 1, label: 'Page 1'),
              AdwDocumentPage(pageNumber: 2, label: 'Page 2'),
            ],
          ),
        ],
      );
      addTearDown(controller.dispose);

      await tester
          .pumpWidget(_wrapApp(AdwDocumentView(controller: controller)));
      await tester.pumpAndSettle();

      controller.setShowSidebar(true);
      await tester.pumpAndSettle();

      expect(controller.sidebarMode, AdwDocumentSidebarMode.contents);
      await tester.tap(find.bySemanticsLabel('Pages'));
      await tester.pumpAndSettle();
      expect(controller.sidebarMode, AdwDocumentSidebarMode.pages);

      await tester.tap(find.bySemanticsLabel('Contents'));
      await tester.pumpAndSettle();
      expect(controller.sidebarMode, AdwDocumentSidebarMode.contents);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
