import 'adw_storage_types.dart';

class _StubStorageProvider implements AdwStorageProvider {
  const _StubStorageProvider();

  @override
  Future<List<AdwStorageVolume>> listVolumes() async => const [];

  @override
  Future<AdwStorageActionResult> mountVolume(AdwStorageVolume volume) async =>
      const AdwStorageActionResult.unsupported();

  @override
  Future<AdwStorageActionResult> unmountVolume(AdwStorageVolume volume) async =>
      const AdwStorageActionResult.unsupported();

  @override
  Future<AdwStorageActionResult> ejectVolume(AdwStorageVolume volume) async =>
      const AdwStorageActionResult.unsupported();

  @override
  Stream<List<AdwStorageVolume>> watchVolumes({
    Duration pollInterval = const Duration(seconds: 3),
  }) =>
      Stream<List<AdwStorageVolume>>.value(const []);
}

AdwStorageProvider createStorageProvider() => const _StubStorageProvider();
