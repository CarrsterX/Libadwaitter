import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

Finder _findEntryLabel(String label) {
  return find.descendant(
    of: find.byType(AdwItemView<AdwFileEntry>),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Text && widget.data?.replaceAll('\u200B', '') == label,
      description: 'Text matching "$label" ignoring zero-width spaces',
    ),
  );
}

void main() {
  testWidgets(
      'AdwFileView renders with AdwMemoryFileBackend, built-in icons, and exposes scope',
      (WidgetTester tester) async {
    AdwFileViewScope? capturedScope;

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwFileView(
            backend: createAdwMemoryFileBackend(),
            headerBar: Builder(
              builder: (context) {
                capturedScope = AdwFileViewScope.of(context);
                return const AdwFileHeaderBar();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(capturedScope, isNotNull);
    expect(find.byType(AdwFileHeaderBar), findsOneWidget);
    expect(find.byType(AdwFileContentArea), findsOneWidget);
    expect(_findEntryLabel('Documents'), findsOneWidget);
    expect(_findEntryLabel('README.md'), findsOneWidget);
    final pathBar = tester.widget<AdwPathBar>(find.byType(AdwPathBar));
    expect(pathBar.progress, isNull);
  });

  testWidgets(
      'AdwFileViewController creates and deduplicates Untitled Document with Name (X)',
      (WidgetTester tester) async {
    final controller = AdwFileViewController(
      backend: createAdwMemoryFileBackend(),
      config: const AdwFileViewConfig(initialMode: AdwItemViewMode.list),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwFileView(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await controller.createNewDocument();
    await tester.pumpAndSettle();
    expect(
      controller.activeTab!.rawEntries.map((e) => e.name),
      contains('Untitled Document'),
    );
    expect(_findEntryLabel('Untitled Document'), findsOneWidget);

    await controller.createNewDocument();
    await tester.pumpAndSettle();
    expect(
      controller.activeTab!.rawEntries.map((e) => e.name),
      contains('Untitled Document (1)'),
    );
    expect(_findEntryLabel('Untitled Document (1)'), findsOneWidget);
  });

  testWidgets('AdwFileViewController creates, renames, and deletes entries',
      (WidgetTester tester) async {
    final controller = AdwFileViewController(
      backend: createAdwMemoryFileBackend(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwFileView(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await controller.createFolder('Projects');
    await tester.pumpAndSettle();
    expect(_findEntryLabel('Projects'), findsOneWidget);

    final created = controller.activeTab!.rawEntries
        .firstWhere((e) => e.name == 'Projects');
    await controller.renameEntry(created, 'Work');
    await tester.pumpAndSettle();
    expect(_findEntryLabel('Work'), findsOneWidget);
    expect(_findEntryLabel('Projects'), findsNothing);

    final renamed =
        controller.activeTab!.rawEntries.firstWhere((e) => e.name == 'Work');
    await controller.deleteEntry(renamed);
    await tester.pumpAndSettle();
    expect(_findEntryLabel('Work'), findsNothing);
  });

  testWidgets(
      'AdwFileViewController toggles view mode, zoom, sort, and hidden files',
      (WidgetTester tester) async {
    final controller = AdwFileViewController(
      backend: createAdwMemoryFileBackend(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwFileView(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.viewMode, AdwItemViewMode.grid);
    controller.toggleViewMode();
    await tester.pumpAndSettle();
    expect(controller.viewMode, AdwItemViewMode.list);

    expect(controller.zoomLevel, AdwItemZoomLevel.medium);
    controller.zoomIn();
    await tester.pumpAndSettle();
    expect(controller.zoomLevel, AdwItemZoomLevel.large);

    expect(find.text('.config'), findsNothing);
    controller.toggleShowHidden();
    await tester.pumpAndSettle();
    expect(find.text('.config'), findsOneWidget);
  });

  testWidgets('AdwFileViewController navigates history (back/forward/up)',
      (WidgetTester tester) async {
    final controller = AdwFileViewController(
      backend: createAdwMemoryFileBackend(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwFileView(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.activeTab!.currentPath, '/home/user');

    await tester.tap(_findEntryLabel('Documents'));
    await tester.pumpAndSettle();

    expect(controller.activeTab!.currentPath, '/home/user/Documents');
    expect(controller.activeTab!.canGoBack, isTrue);

    controller.goBack();
    await tester.pumpAndSettle();
    expect(controller.activeTab!.currentPath, '/home/user');
    expect(controller.activeTab!.canGoForward, isTrue);

    controller.goForward();
    await tester.pumpAndSettle();
    expect(controller.activeTab!.currentPath, '/home/user/Documents');

    controller.goUp();
    await tester.pumpAndSettle();
    expect(controller.activeTab!.currentPath, '/home/user');
  });

  testWidgets(
      'AdwTabOverview above AdwFileView renders thumbnails without missing AdwFileViewScope',
      (tester) async {
    final controller = AdwFileViewController(
      backend: createAdwMemoryFileBackend(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: ValueListenableBuilder<bool>(
            valueListenable: controller.overviewOpen,
            builder: (context, open, _) => AdwTabOverview(
              controller: controller.tabController,
              open: open,
              onOpenChanged: controller.setOverviewOpen,
              child: AdwFileView(controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.showAllTabs();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AdwFileView intercepts system back to navigate folder history before popping route',
      (tester) async {
    final controller = AdwFileViewController(
      backend: createAdwMemoryFileBackend(),
    );
    addTearDown(controller.dispose);
    final navKey = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      AdwApplication(
        home: Navigator(
          key: navKey,
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (context, _, __) => const AdwWindow(
              child: SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    navKey.currentState!.push(
      PageRouteBuilder<void>(
        pageBuilder: (context, _, __) => AdwWindow(
          child: AdwFileView(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await controller.navigateTabTo(
      controller.tabController.selectedPage!,
      controller.activeTab!,
      '/home/user/Documents',
    );
    await tester.pumpAndSettle();
    expect(controller.activeTab!.currentPath, '/home/user/Documents');
    expect(controller.activeTab!.canGoBack, isTrue);

    // First back goes to /home/user without popping the route.
    final firstPop = await navKey.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(firstPop, isFalse);
    expect(controller.activeTab!.currentPath, '/home/user');
    expect(controller.activeTab!.canGoBack, isFalse);

    // Second back pops the route now that folder history is at root.
    final secondPop = await navKey.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(secondPop, isTrue);
  });
}
