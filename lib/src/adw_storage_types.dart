import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;

/// Classification of a storage volume or partition.
enum AdwStorageVolumeKind {
  internal,
  removable,
  optical,
  network,
  virtual,
}

/// Immutable snapshot of a mounted or unmounted disk partition or removable drive.
@immutable
class AdwStorageVolume {
  final String id;
  final String name;
  final String? devicePath;
  final String? mountPoint;
  final String? fileSystem;
  final AdwStorageVolumeKind kind;
  final bool isMounted;
  final bool isRemovable;
  final bool isReadOnly;
  final bool isSystem;
  final int totalBytes;
  final int freeBytes;

  const AdwStorageVolume({
    required this.id,
    required this.name,
    this.devicePath,
    this.mountPoint,
    this.fileSystem,
    this.kind = AdwStorageVolumeKind.internal,
    this.isMounted = false,
    this.isRemovable = false,
    this.isReadOnly = false,
    this.isSystem = false,
    this.totalBytes = 0,
    this.freeBytes = 0,
  });

  int get usedBytes => totalBytes > freeBytes ? totalBytes - freeBytes : 0;

  double get usedFraction {
    if (totalBytes <= 0) return 0.0;
    return (usedBytes / totalBytes).clamp(0.0, 1.0);
  }

  bool get canMount =>
      !isMounted && devicePath != null && devicePath!.isNotEmpty;

  bool get canUnmount => isMounted && !isSystem;

  bool get canEject => isRemovable;

  AdwStorageVolume copyWith({
    String? id,
    String? name,
    String? devicePath,
    String? mountPoint,
    String? fileSystem,
    AdwStorageVolumeKind? kind,
    bool? isMounted,
    bool? isRemovable,
    bool? isReadOnly,
    bool? isSystem,
    int? totalBytes,
    int? freeBytes,
    bool clearMountPoint = false,
  }) {
    return AdwStorageVolume(
      id: id ?? this.id,
      name: name ?? this.name,
      devicePath: devicePath ?? this.devicePath,
      mountPoint: clearMountPoint ? null : (mountPoint ?? this.mountPoint),
      fileSystem: fileSystem ?? this.fileSystem,
      kind: kind ?? this.kind,
      isMounted: isMounted ?? this.isMounted,
      isRemovable: isRemovable ?? this.isRemovable,
      isReadOnly: isReadOnly ?? this.isReadOnly,
      isSystem: isSystem ?? this.isSystem,
      totalBytes: totalBytes ?? this.totalBytes,
      freeBytes: freeBytes ?? this.freeBytes,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AdwStorageVolume &&
        other.id == id &&
        other.name == name &&
        other.devicePath == devicePath &&
        other.mountPoint == mountPoint &&
        other.fileSystem == fileSystem &&
        other.kind == kind &&
        other.isMounted == isMounted &&
        other.isRemovable == isRemovable &&
        other.isReadOnly == isReadOnly &&
        other.isSystem == isSystem &&
        other.totalBytes == totalBytes &&
        other.freeBytes == freeBytes;
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        devicePath,
        mountPoint,
        fileSystem,
        kind,
        isMounted,
        isRemovable,
        isReadOnly,
        isSystem,
        totalBytes,
        freeBytes,
      );
}

/// Result of a mount, unmount, or eject operation on [AdwStorageVolume].
@immutable
class AdwStorageActionResult {
  final bool success;
  final bool unsupported;
  final String? mountPoint;
  final String? message;

  const AdwStorageActionResult({
    required this.success,
    this.unsupported = false,
    this.mountPoint,
    this.message,
  });

  const AdwStorageActionResult.ok({
    this.mountPoint,
    this.message,
  })  : success = true,
        unsupported = false;

  const AdwStorageActionResult.error(String this.message)
      : success = false,
        unsupported = false,
        mountPoint = null;

  const AdwStorageActionResult.unsupported([
    this.message = 'Storage action is not supported on this platform.',
  ])  : success = false,
        unsupported = true,
        mountPoint = null;
}

/// Pluggable storage provider for listing, watching, mounting, unmounting,
/// and ejecting disk partitions and removable drives.
abstract class AdwStorageProvider {
  Future<List<AdwStorageVolume>> listVolumes();

  Future<AdwStorageActionResult> mountVolume(AdwStorageVolume volume);

  Future<AdwStorageActionResult> unmountVolume(AdwStorageVolume volume);

  Future<AdwStorageActionResult> ejectVolume(AdwStorageVolume volume);

  Stream<List<AdwStorageVolume>> watchVolumes({
    Duration pollInterval = const Duration(seconds: 3),
  });
}

/// Event-driven in-memory [AdwStorageProvider] for Web demos and tests.
class AdwMemoryStorageProvider implements AdwStorageProvider {
  List<AdwStorageVolume> _volumes;
  final StreamController<List<AdwStorageVolume>> _controller =
      StreamController<List<AdwStorageVolume>>.broadcast();
  bool _disposed = false;

  AdwMemoryStorageProvider([List<AdwStorageVolume> initial = const []])
      : _volumes = List<AdwStorageVolume>.from(initial);

  /// Creates an in-memory provider seeded with a virtual system volume and a
  /// removable USB drive.
  factory AdwMemoryStorageProvider.demo() {
    const gb = 1024 * 1024 * 1024;
    return AdwMemoryStorageProvider(const [
      AdwStorageVolume(
        id: 'virtual-system',
        name: 'System',
        devicePath: '/dev/vda1',
        mountPoint: '/home/user',
        fileSystem: 'ext4',
        kind: AdwStorageVolumeKind.virtual,
        isMounted: true,
        isSystem: true,
        totalBytes: 128 * gb,
        freeBytes: 54 * gb,
      ),
      AdwStorageVolume(
        id: 'virtual-usb',
        name: 'USB Drive',
        devicePath: '/dev/sdb1',
        mountPoint: '/media/usb',
        fileSystem: 'vfat',
        kind: AdwStorageVolumeKind.removable,
        isMounted: true,
        isRemovable: true,
        totalBytes: 32 * gb,
        freeBytes: 19756849561, // ~18.4 GB
      ),
    ]);
  }

  void setVolumes(List<AdwStorageVolume> next) {
    if (_disposed) return;
    _volumes = List<AdwStorageVolume>.from(next);
    _controller.add(List<AdwStorageVolume>.unmodifiable(_volumes));
  }

  @override
  Future<List<AdwStorageVolume>> listVolumes() async =>
      List<AdwStorageVolume>.unmodifiable(_volumes);

  @override
  Future<AdwStorageActionResult> mountVolume(AdwStorageVolume volume) async {
    final idx = _volumes.indexWhere((v) => v.id == volume.id);
    if (idx == -1) {
      return const AdwStorageActionResult.error('Volume not found');
    }
    final target = _volumes[idx];
    final mountPoint = target.mountPoint ?? '/media/${target.id}';
    _volumes[idx] = target.copyWith(
      isMounted: true,
      mountPoint: mountPoint,
    );
    _controller.add(List<AdwStorageVolume>.unmodifiable(_volumes));
    return AdwStorageActionResult.ok(mountPoint: mountPoint);
  }

  @override
  Future<AdwStorageActionResult> unmountVolume(AdwStorageVolume volume) async {
    final idx = _volumes.indexWhere((v) => v.id == volume.id);
    if (idx == -1) {
      return const AdwStorageActionResult.error('Volume not found');
    }
    final target = _volumes[idx];
    if (target.isSystem) {
      return const AdwStorageActionResult.error('Cannot unmount system volume');
    }
    _volumes[idx] = target.copyWith(
      isMounted: false,
      clearMountPoint: true,
    );
    _controller.add(List<AdwStorageVolume>.unmodifiable(_volumes));
    return const AdwStorageActionResult.ok(message: 'Unmounted');
  }

  @override
  Future<AdwStorageActionResult> ejectVolume(AdwStorageVolume volume) async {
    final idx = _volumes.indexWhere((v) => v.id == volume.id);
    if (idx == -1) {
      return const AdwStorageActionResult.error('Volume not found');
    }
    if (!_volumes[idx].isRemovable) {
      return const AdwStorageActionResult.error('Volume is not removable');
    }
    _volumes.removeAt(idx);
    _controller.add(List<AdwStorageVolume>.unmodifiable(_volumes));
    return AdwStorageActionResult.ok(message: 'Ejected ${volume.name}');
  }

  @override
  Stream<List<AdwStorageVolume>> watchVolumes({
    Duration pollInterval = const Duration(seconds: 3),
  }) async* {
    yield List<AdwStorageVolume>.unmodifiable(_volumes);
    yield* _controller.stream;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _controller.close();
  }
}
