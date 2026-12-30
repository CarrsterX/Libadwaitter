import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

void main() {
  testWidgets('libadwaitter re-exports Adwaitter widgets and platform helpers',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const AdwApplication(
        home: AdwWindow(
          child: AdwToolbarView(
            topBar: AdwHeaderBar(
              title: Text('Libadwaitter Smoke Test'),
              showWindowControls: false,
            ),
            content: Center(
              child: AdwDragSource(
                text: 'Hello World!',
                child: Text('Draggable File'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Libadwaitter Smoke Test'), findsOneWidget);
    expect(find.text('Draggable File'), findsOneWidget);
  });

  testWidgets('AdwPortal routes system notifications and events on Windows',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    const testChannel = MethodChannel('libadwaitter/portal_windows_test');
    AdwPortal.setChannelForTesting(testChannel);

    final recorded = <MethodCall>[];
    bool permissionGranted = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(testChannel, (MethodCall call) async {
      recorded.add(call);
      switch (call.method) {
        case 'requestNotificationPermission':
          return <String, Object?>{
            'status': permissionGranted ? 'granted' : 'denied',
            'value': permissionGranted,
            if (!permissionGranted)
              'errorMessage': 'Notifications are disabled in Windows Settings.',
          };
        case 'sendNotification':
        case 'withdrawNotification':
          return <String, Object?>{'status': 'granted'};
        default:
          return null;
      }
    });

    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(testChannel, null);
      AdwPortal.resetChannelForTesting();
      debugDefaultTargetPlatformOverride = null;
    });

    final events = <AdwNotificationEvent>[];
    final sub = AdwPortal.notificationEvents.listen(events.add);
    addTearDown(sub.cancel);

    final permGranted = await AdwPortal.requestNotificationPermission();
    expect(permGranted.isGranted, isTrue);
    expect(permGranted.value, isTrue);

    permissionGranted = false;
    final permDenied = await AdwPortal.requestNotificationPermission();
    expect(permDenied.isDenied, isTrue);
    expect(permDenied.value, isFalse);

    final sent = await AdwPortal.sendNotification(
      id: 'win-notif-1',
      title: 'Hello Windows',
      body: 'Body text',
      iconName: 'assets/icons/libadwaitter-symbolic.png',
      priority: AdwNotificationPriority.high,
      payload: 'demo-payload',
      actions: const [
        AdwNotificationAction(id: 'open', label: 'Open'),
      ],
    );
    expect(sent.isGranted, isTrue);

    final sendArgs = recorded.last.arguments as Map<Object?, Object?>;
    expect(sendArgs['id'], 'win-notif-1');
    expect(sendArgs['title'], 'Hello Windows');
    expect(sendArgs['body'], 'Body text');
    expect(sendArgs['iconName'], 'assets/icons/libadwaitter-symbolic.png');
    expect(sendArgs['priority'], 'high');
    expect(sendArgs['payload'], 'demo-payload');
    expect(sendArgs['actions'], [
      <String, String>{'id': 'open', 'label': 'Open'},
    ]);

    final withdrawn = await AdwPortal.withdrawNotification('win-notif-1');
    expect(withdrawn.isGranted, isTrue);
    expect(recorded.last.method, 'withdrawNotification');
    expect((recorded.last.arguments as Map<Object?, Object?>)['id'],
        'win-notif-1');

    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      testChannel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('onNotificationAction', <String, Object?>{
          'id': 'win-notif-1',
          'actionId': '',
          'payload': 'demo-payload',
        }),
      ),
      (_) {},
    );
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      testChannel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('onNotificationAction', <String, Object?>{
          'id': 'win-notif-1',
          'actionId': 'open',
          'payload': 'demo-payload',
        }),
      ),
      (_) {},
    );
    await tester.pump();

    expect(events, hasLength(2));
    expect(events[0].notificationId, 'win-notif-1');
    expect(events[0].isDefaultAction, isTrue);
    expect(events[0].payload, 'demo-payload');
    expect(events[1].notificationId, 'win-notif-1');
    expect(events[1].isDefaultAction, isFalse);
    expect(events[1].actionId, 'open');
  });

  testWidgets(
      'AdwMediaSession publishes state and receives SMTC commands on Windows',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    const testChannel = MethodChannel('libadwaitter/media_windows_test');
    AdwMediaSession.setChannelForTesting(testChannel);

    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(testChannel, (MethodCall call) async {
      calls.add(call);
      return null;
    });

    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(testChannel, null);
      AdwMediaSession.resetChannelForTesting();
      debugDefaultTargetPlatformOverride = null;
    });

    final received = <AdwMediaCommand>[];
    final sub = AdwMediaSession.commands.listen(received.add);
    addTearDown(sub.cancel);

    await AdwMediaSession.setMetadata(
      const AdwMediaMetadata(
        title: 'Aurora Borealis',
        artist: 'GNOME Soundscape',
        album: 'Adwaita Sessions',
        duration: Duration(minutes: 3, seconds: 42),
      ),
    );
    await AdwMediaSession.setPlaybackState(
      status: AdwPlaybackStatus.playing,
      position: const Duration(seconds: 42),
      loopMode: AdwLoopMode.playlist,
      shuffle: true,
    );
    await AdwMediaSession.setPosition(const Duration(seconds: 90));
    await AdwMediaSession.dispose();

    expect(
      calls.map((c) => c.method).toList(),
      <String>['setMetadata', 'setPlaybackState', 'setPosition', 'dispose'],
    );
    final metaArgs = calls[0].arguments as Map<Object?, Object?>;
    expect(metaArgs['title'], 'Aurora Borealis');
    expect(metaArgs['artist'], 'GNOME Soundscape');
    expect(metaArgs['album'], 'Adwaita Sessions');
    expect(metaArgs['durationUs'],
        const Duration(minutes: 3, seconds: 42).inMicroseconds);

    final stateArgs = calls[1].arguments as Map<Object?, Object?>;
    expect(stateArgs['status'], 'playing');
    expect(stateArgs['loopMode'], 'playlist');
    expect(stateArgs['shuffle'], isTrue);

    for (final payload in const [
      <String, Object?>{'command': 'play'},
      <String, Object?>{'command': 'next'},
      <String, Object?>{'command': 'setPosition', 'positionUs': 15000000},
      <String, Object?>{'command': 'setLoopMode', 'loopMode': 'track'},
      <String, Object?>{'command': 'setShuffle', 'shuffle': false},
    ]) {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        testChannel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onMediaCommand', payload),
        ),
        (_) {},
      );
    }
    await tester.pump();

    expect(received, hasLength(5));
    expect(received[0].type, AdwMediaCommandType.play);
    expect(received[1].type, AdwMediaCommandType.next);
    expect(received[2].type, AdwMediaCommandType.setPosition);
    expect(received[2].position, const Duration(seconds: 15));
    expect(received[3].type, AdwMediaCommandType.setLoopMode);
    expect(received[3].loopMode, AdwLoopMode.track);
    expect(received[4].type, AdwMediaCommandType.setShuffle);
    expect(received[4].shuffle, isFalse);
  });

  testWidgets(
      'AdwDragAndDrop, AdwPortal.share, and AdwPortal.pickEmoji work on Windows',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    const dndChannel = MethodChannel('libadwaitter/dnd_windows_test');
    const portalChannel = MethodChannel('libadwaitter/portal_dnd_windows_test');
    AdwDragAndDrop.setChannelForTesting(dndChannel);
    AdwPortal.setChannelForTesting(portalChannel);

    final dndCalls = <MethodCall>[];
    final portalCalls = <MethodCall>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(dndChannel, (MethodCall call) async {
      dndCalls.add(call);
      if (call.method == 'startDrag') {
        return true;
      }
      return null;
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(portalChannel, (MethodCall call) async {
      portalCalls.add(call);
      switch (call.method) {
        case 'share':
          return <String, Object?>{'status': 'granted'};
        case 'pickEmoji':
          return <String, Object?>{'status': 'granted', 'value': '🪟'};
        default:
          return null;
      }
    });

    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(dndChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(portalChannel, null);
      AdwDragAndDrop.resetChannelForTesting();
      AdwPortal.resetChannelForTesting();
      debugDefaultTargetPlatformOverride = null;
    });

    final dropEvents = <AdwDropEvent>[];
    final sub = AdwDragAndDrop.events.listen(dropEvents.add);
    addTearDown(sub.cancel);

    final started = await AdwDragAndDrop.startDrag(
      files: const [r'C:\Users\demo\example.txt'],
      text: 'Hello Windows!',
      position: const Offset(120, 240),
    );
    expect(started, isTrue);
    expect(dndCalls, hasLength(1));
    expect(dndCalls.first.method, 'startDrag');
    final startArgs = dndCalls.first.arguments as Map<Object?, Object?>;
    expect(startArgs['files'], const [r'C:\Users\demo\example.txt']);
    expect(startArgs['text'], 'Hello Windows!');

    for (final ev in const [
      <String, Object?>{'type': 'enter', 'x': 50.0, 'y': 60.0},
      <String, Object?>{
        'type': 'drop',
        'x': 55.0,
        'y': 65.0,
        'files': [r'C:\Temp\dropped.txt'],
      },
    ]) {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        dndChannel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onDropEvent', ev),
        ),
        (_) {},
      );
    }
    await tester.pump();

    expect(dropEvents, hasLength(2));
    expect(dropEvents[0].type, AdwDropEventType.enter);
    expect(dropEvents[1].type, AdwDropEventType.drop);
    expect(dropEvents[1].files, const [r'C:\Temp\dropped.txt']);

    final shareRes = await AdwPortal.share(
      title: 'Share Windows',
      subject: 'Subject',
      text: 'Shared text',
      filePaths: const [r'C:\Temp\dropped.txt'],
    );
    expect(shareRes.isGranted, isTrue);

    final emojiRes = await AdwPortal.pickEmoji(x: 100, y: 200);
    expect(emojiRes.isGranted, isTrue);
    expect(emojiRes.value, '🪟');
    expect(portalCalls.map((c) => c.method).toList(), ['share', 'pickEmoji']);
  });

  test(
      'AdwPortal routes admin authorization, startElevated, and startCommand on Windows',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    const portalChannel = MethodChannel('libadwaitter/portal_admin_windows');
    AdwPortal.setChannelForTesting(portalChannel);

    Future<void> emitEvent(Map<String, Object?> payload) async {
      final data = const StandardMethodCodec().encodeMethodCall(
        MethodCall('onProcessEvent', payload),
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(portalChannel.name, data, (_) {});
    }

    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(portalChannel, (MethodCall call) async {
      calls.add(call);
      switch (call.method) {
        case 'checkElevationSupport':
          return <String, Object?>{'status': 'granted', 'value': true};
        case 'requestAdminAuthorization':
          final args = call.arguments as Map<Object?, Object?>;
          final interactive = args['allowUserInteraction'] == true;
          return <String, Object?>{
            'status': interactive ? 'granted' : 'denied',
            'value': interactive,
            if (!interactive) 'errorMessage': 'Not elevated.',
          };
        case 'startElevated':
          return <String, Object?>{'status': 'granted', 'value': 'win_1'};
        case 'startCommand':
          return <String, Object?>{'status': 'granted', 'value': 'win_2'};
        default:
          return null;
      }
    });

    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(portalChannel, null);
      AdwPortal.resetChannelForTesting();
      debugDefaultTargetPlatformOverride = null;
    });

    final support = await AdwPortal.checkElevationSupport();
    expect(support.isGranted, isTrue);
    expect(support.value, isTrue);

    final silentCheck = await AdwPortal.requestAdminAuthorization(
      allowUserInteraction: false,
    );
    expect(silentCheck.isDenied, isTrue);
    expect(silentCheck.value, isFalse);
    expect(silentCheck.errorMessage, 'Not elevated.');

    final interactiveCheck = await AdwPortal.requestAdminAuthorization();
    expect(interactiveCheck.isGranted, isTrue);
    expect(interactiveCheck.value, isTrue);

    // Relative paths and batch scripts are rejected before reaching native.
    final relErr = await AdwPortal.runElevated('whoami');
    expect(relErr.isError, isTrue);
    final batErr = await AdwPortal.runElevated(r'C:\Temp\script.bat');
    expect(batErr.isError, isTrue);
    final nulErr = await AdwPortal.runElevated(
      r'C:\Windows\System32\whoami.exe',
      arguments: const ['/priv\u0000evil'],
    );
    expect(nulErr.isError, isTrue);

    final elevatedFuture = AdwPortal.runElevated(
      r'C:\Windows\System32\whoami.exe',
      arguments: const ['/priv'],
    );
    await Future<void>.delayed(Duration.zero);
    await emitEvent(<String, Object?>{
      'id': 'win_1',
      'type': 'stdout',
      'data': Uint8List.fromList('Elevated OK\n'.codeUnits),
    });
    await emitEvent(<String, Object?>{
      'id': 'win_1',
      'type': 'done',
      'status': 'granted',
      'value': <String, Object?>{
        'exitCode': 0,
        'stdout': 'Elevated OK\n',
        'stderr': '',
      },
    });
    final elevatedRes = await elevatedFuture;
    expect(elevatedRes.isGranted, isTrue);
    expect(elevatedRes.value?.isSuccess, isTrue);
    expect(elevatedRes.value?.stdout, 'Elevated OK\n');

    final cmdFuture = AdwPortal.runCommand(
      'cmd',
      arguments: const ['/c', 'ver'],
      workingDirectory: r'C:\Temp',
      detached: false,
    );
    await Future<void>.delayed(Duration.zero);
    await emitEvent(<String, Object?>{
      'id': 'win_2',
      'type': 'stdout',
      'data': Uint8List.fromList('Normal OK\n'.codeUnits),
    });
    await emitEvent(<String, Object?>{
      'id': 'win_2',
      'type': 'done',
      'status': 'granted',
      'value': <String, Object?>{
        'exitCode': 0,
        'stdout': 'Normal OK\n',
        'stderr': '',
      },
    });
    final cmdRes = await cmdFuture;
    expect(cmdRes.isGranted, isTrue);
    expect(cmdRes.value?.exitCode, 0);
    expect(cmdRes.value?.stdout, 'Normal OK\n');

    expect(
      calls.map((c) => c.method).toList(),
      [
        'checkElevationSupport',
        'requestAdminAuthorization',
        'requestAdminAuthorization',
        'startElevated',
        'startCommand',
      ],
    );
    final cmdArgs = calls.last.arguments as Map<Object?, Object?>;
    expect(cmdArgs['executable'], 'cmd');
    expect(cmdArgs['arguments'], const ['/c', 'ver']);
    expect(cmdArgs['workingDirectory'], r'C:\Temp');
    expect(cmdArgs['detached'], isFalse);
  });

  test(
      'AdwPortal streams split UTF-8 chunks, preserves 126/127 metadata, and cancels',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    const portalChannel = MethodChannel('libadwaitter/portal_linux_stream');
    AdwPortal.setChannelForTesting(portalChannel);

    Future<void> emitEvent(Map<String, Object?> payload) async {
      final data = const StandardMethodCodec().encodeMethodCall(
        MethodCall('onProcessEvent', payload),
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(portalChannel.name, data, (_) {});
    }

    String? cancelledId;
    var nextId = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(portalChannel, (MethodCall call) async {
      switch (call.method) {
        case 'getSandboxInfo':
          return <String, Object?>{
            'isFlatpak': false,
            'isSnap': true,
            'isWayland': true,
            'snapName': 'demo',
            'snapConfinement': 'strict',
          };
        case 'startElevated':
          final args = call.arguments as Map<Object?, Object?>;
          if (args['executable'] == '/usr/bin/denied') {
            return <String, Object?>{'status': 'granted', 'value': 'lin_2'};
          }
          if (args['executable'] == '/usr/bin/sandboxed') {
            return <String, Object?>{
              'status': 'unsupported',
              'errorMessage': 'Blocked inside Flatpak sandbox.',
            };
          }
          nextId += 1;
          return <String, Object?>{
            'status': 'granted',
            'value': 'lin_stream_$nextId',
          };
        case 'cancelProcess':
          final args = call.arguments as Map<Object?, Object?>;
          cancelledId = args['id'] as String?;
          return true;
        default:
          return null;
      }
    });

    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(portalChannel, null);
      AdwPortal.resetChannelForTesting();
      debugDefaultTargetPlatformOverride = null;
    });

    final sandbox = await AdwPortal.getSandboxInfo();
    expect(sandbox.isSnap, isTrue);
    expect(sandbox.snapConfinement, 'strict');
    expect(sandbox.isStrictSnap, isTrue);
    expect(sandbox.isSandboxed, isTrue);

    final relErr =
        await AdwPortal.startElevated('id', arguments: const ['-un']);
    expect(relErr.isError, isTrue);

    final unsup = await AdwPortal.startElevated('/usr/bin/sandboxed');
    expect(unsup.isUnsupported, isTrue);
    expect(unsup.errorMessage, contains('Flatpak'));

    final deniedFuture = AdwPortal.runElevated('/usr/bin/denied');
    await Future<void>.delayed(Duration.zero);
    await emitEvent(<String, Object?>{
      'id': 'lin_2',
      'type': 'stderr',
      'data': Uint8List.fromList('Not authorized\n'.codeUnits),
    });
    await emitEvent(<String, Object?>{
      'id': 'lin_2',
      'type': 'done',
      'status': 'denied',
      'errorMessage': 'Not authorized\n',
      'value': <String, Object?>{
        'exitCode': 127,
        'stdout': '',
        'stderr': 'Not authorized\n',
      },
    });
    final denied = await deniedFuture;
    expect(denied.isDenied, isTrue);
    expect(denied.value?.exitCode, 127);
    expect(denied.value?.stderr, 'Not authorized\n');
    expect(denied.errorMessage, 'Not authorized\n');

    final started = await AdwPortal.startElevated('/usr/bin/id');
    expect(started.isGranted, isTrue);
    final session = started.value!;
    final outChunks = <String>[];
    final errChunks = <String>[];
    final outSub = session.stdout.listen(outChunks.add);
    final errSub = session.stderr.listen(errChunks.add);

    // Split UTF-8 "café" (0x63 0x61 0x66 0xC3 0xA9) across two chunks.
    await emitEvent(<String, Object?>{
      'id': session.id,
      'type': 'stdout',
      'data': Uint8List.fromList([0x63, 0x61, 0x66, 0xC3]),
    });
    await emitEvent(<String, Object?>{
      'id': session.id,
      'type': 'stdout',
      'data': Uint8List.fromList([0xA9, 0x0A]),
    });
    await emitEvent(<String, Object?>{
      'id': session.id,
      'type': 'stderr',
      'data': Uint8List.fromList('warn'.codeUnits),
    });
    expect(await session.cancel(), isTrue);
    expect(cancelledId, session.id);

    await emitEvent(<String, Object?>{
      'id': session.id,
      'type': 'done',
      'status': 'cancelled',
      'errorMessage': 'Prompt dismissed (or exit 126).',
      'value': <String, Object?>{
        'exitCode': 126,
        'stdout': 'café\n',
        'stderr': 'warn',
      },
    });
    final done = await session.done;
    await outSub.cancel();
    await errSub.cancel();
    expect(done.isCancelled, isTrue);
    expect(done.value?.exitCode, 126);
    expect(done.value?.stderr, 'warn');
    expect(done.errorMessage, contains('126'));
    expect(outChunks.join(), 'café\n');
    expect(errChunks.join(), 'warn');

    // AdwPty rejects embedded NUL bytes and '=' in environment keys.
    expect(
      await AdwPty.start(
        executable: '/bin/sh',
        environment: const {'BAD=KEY': 'value'},
      ),
      isNull,
    );
    expect(
      await AdwPty.start(
        executable: '/bin/sh',
        environment: const {'GOOD_KEY': 'val\u0000ue'},
      ),
      isNull,
    );
  });

  testWidgets('AdwSystemTray channel works on Windows and forwards events',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    const trayChannel = MethodChannel('libadwaitter/tray');
    AdwSystemTray.setChannelForTesting(trayChannel);

    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(trayChannel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'isAvailable':
        case 'show':
          return true;
        default:
          return null;
      }
    });

    final receivedEvents = <AdwTrayEvent>[];
    final sub = AdwSystemTray.events.listen(receivedEvents.add);

    addTearDown(() async {
      await sub.cancel();
      messenger.setMockMethodCallHandler(trayChannel, null);
      AdwSystemTray.resetChannelForTesting();
      debugDefaultTargetPlatformOverride = null;
    });

    expect(await AdwSystemTray.isAvailable(), isTrue);

    final shown = await AdwSystemTray.show(
      title: 'Demo App',
      tooltip: 'Demo Tooltip',
      iconName: 'applications-system-symbolic',
      menuItems: const [
        AdwTrayMenuItem(id: 'show', label: 'Show Window'),
        AdwTrayMenuItem.separator(),
        AdwTrayMenuItem(id: 'quit', label: 'Quit', enabled: true),
      ],
    );
    expect(shown, isTrue);

    await AdwSystemTray.updateMenu(const [
      AdwTrayMenuItem(id: 'ping', label: 'Ping'),
    ]);
    await AdwSystemTray.setHideOnClose(true);
    await AdwSystemTray.hideWindow();
    await AdwSystemTray.showWindow();

    const codec = StandardMethodCodec();
    await messenger.handlePlatformMessage(
      trayChannel.name,
      codec.encodeMethodCall(
        const MethodCall('onTrayEvent', {'event': 'activate'}),
      ),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      trayChannel.name,
      codec.encodeMethodCall(
        const MethodCall('onTrayEvent', {
          'event': 'menuItemClicked',
          'itemId': 'ping',
        }),
      ),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      trayChannel.name,
      codec.encodeMethodCall(
        const MethodCall('onTrayEvent', {'event': 'windowHiddenToTray'}),
      ),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      trayChannel.name,
      codec.encodeMethodCall(
        const MethodCall('onTrayEvent', {'event': 'windowRestored'}),
      ),
      (_) {},
    );

    await AdwSystemTray.hide();
    await tester.pump();

    expect(
      calls.map((c) => c.method).toList(),
      [
        'isAvailable',
        'show',
        'updateMenu',
        'setHideOnClose',
        'hideWindow',
        'showWindow',
        'hide',
      ],
    );
    expect(
      receivedEvents.map((e) => (e.type, e.itemId)).toList(),
      [
        (AdwTrayEventType.activate, null),
        (AdwTrayEventType.menuItemClicked, 'ping'),
        (AdwTrayEventType.windowHiddenToTray, null),
        (AdwTrayEventType.windowRestored, null),
      ],
    );
  });

  testWidgets('AdwPortal secondary methods work on Windows', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    const portalChannel = MethodChannel('libadwaitter/portal');
    AdwPortal.setChannelForTesting(portalChannel);

    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(portalChannel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'openUri':
        case 'uninhibit':
          return <String, Object?>{'status': 'granted'};
        case 'openFiles':
          return <String, Object?>{
            'status': 'granted',
            'value': <String>[r'C:\Users\demo\notes.txt'],
          };
        case 'saveFile':
          return <String, Object?>{
            'status': 'granted',
            'value': r'C:\Users\demo\export.txt',
          };
        case 'requestBackground':
        case 'requestCamera':
          return <String, Object?>{'status': 'granted', 'value': true};
        case 'takeScreenshot':
          return <String, Object?>{
            'status': 'granted',
            'value': 'file:///C:/Temp/screenshot.png',
          };
        case 'inhibit':
          return <String, Object?>{
            'status': 'granted',
            'value': 'inhibit_1',
          };
        default:
          return null;
      }
    });

    addTearDown(() {
      messenger.setMockMethodCallHandler(portalChannel, null);
      AdwPortal.resetChannelForTesting();
      debugDefaultTargetPlatformOverride = null;
    });

    final uriRes = await AdwPortal.openUri('https://example.org');
    expect(uriRes.isGranted, isTrue);

    final openRes = await AdwPortal.openFiles(title: 'Pick File');
    expect(openRes.isGranted, isTrue);
    expect(openRes.value, [r'C:\Users\demo\notes.txt']);

    final saveRes = await AdwPortal.saveFile(currentName: 'export.txt');
    expect(saveRes.isGranted, isTrue);
    expect(saveRes.value, r'C:\Users\demo\export.txt');

    final bgRes = await AdwPortal.requestBackground(autostart: true);
    expect(bgRes.isGranted, isTrue);
    expect(bgRes.value, isTrue);

    final camRes = await AdwPortal.requestCamera();
    expect(camRes.isGranted, isTrue);
    expect(camRes.value, isTrue);

    final shotRes = await AdwPortal.takeScreenshot(interactive: false);
    expect(shotRes.isGranted, isTrue);
    expect(shotRes.value, 'file:///C:/Temp/screenshot.png');

    final inhibitRes = await AdwPortal.inhibit(
      reason: 'Rendering export',
      idle: true,
      suspend: true,
      logout: true,
    );
    expect(inhibitRes.isGranted, isTrue);
    expect(inhibitRes.value, 'inhibit_1');

    final uninhibitRes = await AdwPortal.uninhibit('inhibit_1');
    expect(uninhibitRes.isGranted, isTrue);

    expect(
      calls.map((c) => c.method).toList(),
      [
        'openUri',
        'openFiles',
        'saveFile',
        'requestBackground',
        'requestCamera',
        'takeScreenshot',
        'inhibit',
        'uninhibit',
      ],
    );
  });
}
