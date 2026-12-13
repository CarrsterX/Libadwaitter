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
  test('AdwDocumentViewController manages docs, headings, search, and zoom', () async {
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

  testWidgets('AdwDocumentView renders empty state, sidebar, TOC, and search bar', (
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
    expect(tester.widget<AdwSearchBar>(find.byType(AdwSearchBar)).revealed, isTrue);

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
  });

  testWidgets('Non-markdown files trigger AdwToast fallback without adding doc', (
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
    expect(find.text('Only Markdown (.md) files are supported'), findsOneWidget);
  });
}
