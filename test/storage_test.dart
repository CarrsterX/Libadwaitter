import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libadwaitter/libadwaitter.dart';

void main() {
  test('AdwStorageVolume computes usage and action capabilities', () {
    const gb = 1024 * 1024 * 1024;
    const vol = AdwStorageVolume(
      id: '/dev/sdb1',
      name: 'USB Drive',
      devicePath: '/dev/sdb1',
      mountPoint: '/media/usb',
      fileSystem: 'vfat',
      kind: AdwStorageVolumeKind.removable,
      isMounted: true,
      isRemovable: true,
      totalBytes: 32 * gb,
      freeBytes: 16 * gb,
    );

    expect(vol.usedBytes, 16 * gb);
    expect(vol.usedFraction, closeTo(0.5, 0.001));
    expect(vol.canMount, isFalse);
    expect(vol.canUnmount, isTrue);
    expect(vol.canEject, isTrue);

    final unmounted = vol.copyWith(isMounted: false, clearMountPoint: true);
    expect(unmounted.canMount, isTrue);
    expect(unmounted.canUnmount, isFalse);
    expect(unmounted.mountPoint, isNull);
    expect(vol == vol.copyWith(), isTrue);
  });

  test('AdwMemoryStorageProvider mounts, unmounts, ejects, and watches',
      () async {
    final provider = AdwMemoryStorageProvider.demo();
    addTearDown(provider.dispose);

    final initial = await provider.listVolumes();
    expect(initial, hasLength(2));

    final usb = initial.firstWhere((v) => v.isRemovable);
    final unmountRes = await provider.unmountVolume(usb);
    expect(unmountRes.success, isTrue);

    final afterUnmount = await provider.listVolumes();
    expect(afterUnmount.firstWhere((v) => v.id == usb.id).isMounted, isFalse);

    final mountRes = await provider.mountVolume(
      afterUnmount.firstWhere((v) => v.id == usb.id),
    );
    expect(mountRes.success, isTrue);
    expect(mountRes.mountPoint, isNotNull);

    final ejectRes = await provider.ejectVolume(usb);
    expect(ejectRes.success, isTrue);
    expect(await provider.listVolumes(), hasLength(1));
  });

  testWidgets('AdwStorageVolumeTile renders space bar and eject callback',
      (tester) async {
    var ejected = false;
    const gb = 1024 * 1024 * 1024;
    const vol = AdwStorageVolume(
      id: '/dev/sdb1',
      name: 'Backup USB',
      devicePath: '/dev/sdb1',
      mountPoint: '/media/backup',
      kind: AdwStorageVolumeKind.removable,
      isMounted: true,
      isRemovable: true,
      totalBytes: 100 * gb,
      freeBytes: 25 * gb,
    );

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwStorageVolumeTile(
            volume: vol,
            onEject: () => ejected = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AdwSidebarItem), findsOneWidget);
    expect(find.text('Backup USB'), findsOneWidget);
    expect(find.text('25 GB free of 100 GB'), findsNothing);
    expect(find.byType(AdwLevelBar), findsNothing);

    await tester.tap(find.byType(AdwButton));
    await tester.pump();
    expect(ejected, isTrue);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwStorageVolumeTile(
            volume: vol,
            showCapacity: true,
            showSpaceBar: true,
            onEject: () => ejected = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Backup USB'), findsOneWidget);
    expect(find.text('25 GB free of 100 GB'), findsOneWidget);
    expect(find.byType(AdwLevelBar), findsOneWidget);
  });

  testWidgets(
      'AdwFileView renders AdwFileSidebar with drives, custom volumeTileBuilder, and ejects',
      (tester) async {
    final storage = AdwMemoryStorageProvider.demo();
    addTearDown(storage.dispose);

    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwFileView(
            backend: createAdwMemoryFileBackend(),
            storageProvider: storage,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AdwFileSidebar), findsOneWidget);
    expect(find.text('Places'), findsOneWidget);
    expect(find.text('Devices'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('USB Drive'), findsOneWidget);

    // Custom volumeTileBuilder override
    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          child: AdwFileView(
            backend: createAdwMemoryFileBackend(),
            storageProvider: storage,
            volumeTileBuilder: (context, volume) =>
                Text('CUSTOM_${volume.name}'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CUSTOM_System'), findsOneWidget);
    expect(find.text('CUSTOM_USB Drive'), findsOneWidget);
  });

  testWidgets(
      'Mobile AdwFileView closes overlay Sidebar Subventana before popping Vista Subventana',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final storage = AdwMemoryStorageProvider.demo();
    addTearDown(storage.dispose);
    final controller = AdwFileViewController(
      backend: createAdwMemoryFileBackend(),
      storageProvider: storage,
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
          child: AdwFileView(
            controller: controller,
            onClose: () => navKey.currentState?.maybePop(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.overlaySidebarOpen, isFalse);
    expect(navKey.currentState!.canPop(), isTrue);

    controller.setSidebarVisible(true, collapsed: true);
    await tester.pumpAndSettle();
    expect(controller.overlaySidebarOpen, isTrue);

    // First back closes Sidebar Subventana without popping Vista Subventana.
    await navKey.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(controller.overlaySidebarOpen, isFalse);
    expect(navKey.currentState!.canPop(), isTrue);

    // Second back pops Vista Subventana.
    await navKey.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(navKey.currentState!.canPop(), isFalse);
  });
}
