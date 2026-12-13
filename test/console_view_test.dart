import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

class _FakePty implements AdwPty {
  final StreamController<String> _outputController =
      StreamController<String>.broadcast();
  final Completer<int> _exitCompleter = Completer<int>();
  final List<String> written = <String>[];
  bool killed = false;
  int lastCols = 0;
  int lastRows = 0;

  @override
  bool get isNativePty => true;

  @override
  Stream<String> get output => _outputController.stream;

  @override
  Future<int> get exitCode => _exitCompleter.future;

  @override
  Future<void> write(String data) async {
    written.add(data);
  }

  @override
  Future<void> resize(int cols, int rows) async {
    lastCols = cols;
    lastRows = rows;
  }

  @override
  Future<void> kill() async {
    killed = true;
    if (!_exitCompleter.isCompleted) {
      _exitCompleter.complete(0);
    }
    if (!_outputController.isClosed) {
      unawaited(_outputController.close());
    }
  }

  void emitOutput(String chunk) {
    if (!_outputController.isClosed) {
      _outputController.add(chunk);
    }
  }

  void completeExit(int code) {
    if (!_exitCompleter.isCompleted) {
      _exitCompleter.complete(code);
    }
  }
}

String _bufferText(AdwTerminalController ctrl) {
  final buffer = StringBuffer();
  for (int r = 0; r < ctrl.totalLines; r++) {
    final row = ctrl.lineAt(r);
    for (final cell in row) {
      buffer.write(cell.char);
    }
    buffer.writeln();
  }
  return buffer.toString();
}

void main() {
  testWidgets(
      'AdwConsoleView renders with default icons in emulated mode and exposes scope',
      (WidgetTester tester) async {
    AdwConsoleScope? capturedScope;

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwConsoleView(
            config: const AdwConsoleConfig(
              forceEmulated: true,
              autofocus: false,
            ),
            headerBar: Builder(
              builder: (context) {
                capturedScope = AdwConsoleScope.of(context);
                return const AdwConsoleHeaderBar();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(capturedScope, isNotNull);
    expect(capturedScope!.controller.isEmulated, isTrue);
    expect(find.byType(AdwTerminalView), findsOneWidget);
    expect(find.byType(AdwConsoleHeaderBar), findsOneWidget);

    capturedScope!.controller.sendInput('help\r');
    await tester.pump();
    expect(_bufferText(capturedScope!.controller.terminalController),
        contains('Available commands:'));

    capturedScope!.controller.sendInput('clear\r');
    await tester.pump();
    expect(_bufferText(capturedScope!.controller.terminalController),
        isNot(contains('Available commands:')));
  });

  testWidgets('AdwConsoleConfig.emulatedCommandHandler intercepts custom commands',
      (WidgetTester tester) async {
    final controller = AdwConsoleController(
      config: AdwConsoleConfig(
        forceEmulated: true,
        autofocus: false,
        emulatedCommandHandler: (cmd, ctrl) {
          if (cmd == 'ping') {
            ctrl.terminalController.writeln('pong!');
            return true;
          }
          return false;
        },
      ),
    );
    addTearDown(controller.dispose);

    await controller.startSession();
    controller.sendInput('ping\r');
    expect(_bufferText(controller.terminalController), contains('pong!'));

    controller.sendInput('uname\r');
    expect(_bufferText(controller.terminalController),
        contains('AdwaitterOS'));
  });

  testWidgets('Zoom controls update AdwTerminalView fontSize and clamp bounds',
      (WidgetTester tester) async {
    final controller = AdwConsoleController(
      config: const AdwConsoleConfig(
        forceEmulated: true,
        autofocus: false,
        baseFontSize: 14.0,
        minZoomPercent: 80,
        maxZoomPercent: 120,
        zoomStepPercent: 20,
      ),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwConsoleView(
            controller: controller,
            config: controller.config,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    AdwTerminalView terminal() =>
        tester.widget<AdwTerminalView>(find.byType(AdwTerminalView));

    expect(terminal().fontSize, closeTo(14.0, 0.001));

    controller.zoomIn();
    await tester.pump();
    expect(controller.zoomPercent, 120);
    expect(terminal().fontSize, closeTo(16.8, 0.001));

    controller.zoomIn();
    await tester.pump();
    expect(controller.zoomPercent, 120);

    controller.zoomOut();
    controller.zoomOut();
    controller.zoomOut();
    await tester.pump();
    expect(controller.zoomPercent, 80);
    expect(terminal().fontSize, closeTo(11.2, 0.001));

    controller.resetZoom();
    await tester.pump();
    expect(controller.zoomPercent, 100);
  });

  testWidgets(
      'Primary menu opens zoom controls, extra items, and Terminal Options dialog',
      (WidgetTester tester) async {
    const profiles = <AdwShellProfile>[
      AdwShellProfile(
        id: 'bash',
        label: 'Bash',
        executable: '/bin/bash',
      ),
      AdwShellProfile(
        id: 'zsh',
        label: 'Zsh',
        executable: '/bin/zsh',
      ),
    ];

    final controller = AdwConsoleController(
      config: AdwConsoleConfig(
        forceEmulated: true,
        autofocus: false,
        extraMenuItems: (context, ctrl, popover) => [
          AdwPopoverMenuItem(
            label: 'Custom Action',
            onTap: popover.dismiss,
          ),
        ],
      ),
      profileLoader: () async => profiles,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwConsoleView(
            controller: controller,
            config: controller.config,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(AdwConsoleMenuButton));
    await tester.pumpAndSettle();

    expect(find.byType(AdwConsoleZoomControls), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Custom Action'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Paste'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);
    expect(find.text('Terminal Options…'), findsOneWidget);

    await tester.tap(find.text('Terminal Options…'));
    await tester.pumpAndSettle();

    expect(find.byType(AdwConsoleOptionsDialog), findsOneWidget);
    expect(find.text('Terminal Options'), findsOneWidget);
    expect(find.text('Bash'), findsOneWidget);
    expect(find.text('Zsh'), findsOneWidget);
    expect(find.text('Emulated Shell'), findsOneWidget);
  });

  testWidgets(
      'AdwConsoleController streams PTY output, shows restart on exit, and restarts',
      (WidgetTester tester) async {
    final ptyList = <_FakePty>[];
    const bashProfile = AdwShellProfile(
      id: 'bash',
      label: 'Bash',
      executable: '/bin/bash',
    );

    final controller = AdwConsoleController(
      config: const AdwConsoleConfig(
        forceEmulated: false,
        autofocus: false,
      ),
      profileLoader: () async => const <AdwShellProfile>[bashProfile],
      ptyStarter: (profile, {required int cols, required int rows}) async {
        final pty = _FakePty();
        ptyList.add(pty);
        return pty;
      },
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwConsoleView(
            controller: controller,
            config: controller.config,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(ptyList, hasLength(1));
    expect(controller.isNativePty, isTrue);
    expect(controller.isExited, isFalse);

    ptyList.first.emitOutput('hello from pty\r\n');
    await tester.pump();
    expect(_bufferText(controller.terminalController),
        contains('hello from pty'));

    ptyList.first.completeExit(0);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(controller.isExited, isTrue);
    expect(controller.subtitle, 'Session ended');

    await tester.runAsync(() => controller.restartSession());
    await tester.pumpAndSettle();

    expect(ptyList, hasLength(2));
    expect(ptyList.first.killed, isTrue);
    expect(controller.isExited, isFalse);
  });

  testWidgets('AdwConsoleView supports parent-to-atom customization',
      (WidgetTester tester) async {
    final config = const AdwConsoleConfig(
      forceEmulated: true,
      autofocus: false,
    ).copyWith(
      icons: const AdwConsoleIcons().copyWith(
        menuIcon: const Text('C_MENU'),
      ),
    );
    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwConsoleView(
            config: config,
            extraHeaderEndActions: const [Text('C_EXTRA')],
            bottomBar: const Text('C_BOTTOM'),
            terminalBuilder: (context, controller, defaultTerminal) => Column(
              children: [
                const Text('C_TERM_WRAP'),
                Expanded(child: defaultTerminal),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('C_MENU'), findsOneWidget);
    expect(find.text('C_EXTRA'), findsOneWidget);
    expect(find.text('C_BOTTOM'), findsOneWidget);
    expect(find.text('C_TERM_WRAP'), findsOneWidget);
  });
}
