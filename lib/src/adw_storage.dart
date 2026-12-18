import 'adw_storage_stub.dart' if (dart.library.io) 'adw_storage_io.dart'
    as impl;
import 'adw_storage_types.dart';

export 'adw_storage_types.dart';

/// Cross-platform storage & removable-drive bridge for Linux, Windows, macOS,
/// Android, and Web.
///
/// Provides volume discovery (`listVolumes`), mount/unmount/eject actions, and
/// free/total space inspection via [AdwStorageProvider]. Powers [AdwFileView]
/// and can be used directly in custom file or backup utilities.
///
/// {@category PTY & Storage}
class AdwStorage {
  const AdwStorage._();

  /// Creates the platform-appropriate [AdwStorageProvider].
  static AdwStorageProvider createPlatformProvider() =>
      impl.createStorageProvider();

  /// Lists mounted and unmounted partitions and removable drives.
  static Future<List<AdwStorageVolume>> listVolumes() =>
      createPlatformProvider().listVolumes();

  /// Mounts [volume] if supported by the current platform.
  static Future<AdwStorageActionResult> mount(AdwStorageVolume volume) =>
      createPlatformProvider().mountVolume(volume);

  /// Unmounts [volume] if supported by the current platform.
  static Future<AdwStorageActionResult> unmount(AdwStorageVolume volume) =>
      createPlatformProvider().unmountVolume(volume);

  /// Safely ejects/powers off [volume] if supported by the current platform.
  static Future<AdwStorageActionResult> eject(AdwStorageVolume volume) =>
      createPlatformProvider().ejectVolume(volume);

  /// Watches for storage volume additions, removals, and space changes.
  static Stream<List<AdwStorageVolume>> watchVolumes({
    Duration pollInterval = const Duration(seconds: 3),
  }) =>
      createPlatformProvider().watchVolumes(pollInterval: pollInterval);
}
