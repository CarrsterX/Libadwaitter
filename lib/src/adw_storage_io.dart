import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

import 'adw_storage_types.dart';

AdwStorageProvider createStorageProvider() =>
    const AdwPlatformStorageProvider();

/// Native `dart:io` [AdwStorageProvider] for Linux, Windows, macOS, and Android.
class AdwPlatformStorageProvider implements AdwStorageProvider {
  const AdwPlatformStorageProvider();

  @override
  Future<List<AdwStorageVolume>> listVolumes() async {
    try {
      if (Platform.isLinux) {
        return await _listLinuxVolumes();
      }
      if (Platform.isWindows) {
        return await _listWindowsVolumes();
      }
      if (Platform.isMacOS) {
        return await _listMacVolumes();
      }
      if (Platform.isAndroid) {
        return await _listAndroidVolumes();
      }
    } catch (_) {}
    return const [];
  }

  static const Map<String, String> _cLocaleEnv = <String, String>{
    'LC_ALL': 'C',
    'LANG': 'C',
  };

  @override
  Future<AdwStorageActionResult> mountVolume(AdwStorageVolume volume) async {
    final dev = volume.devicePath;
    if (dev == null || dev.isEmpty) {
      return const AdwStorageActionResult.error('Missing device path');
    }
    if (Platform.isLinux) {
      try {
        final res = await Process.run(
          'udisksctl',
          ['mount', '-b', dev, '--no-user-interaction'],
          environment: _cLocaleEnv,
        );
        if (res.exitCode == 0) {
          final out = res.stdout.toString().trim();
          final match = RegExp(r'at\s+(.+?)\.?$').firstMatch(out);
          return AdwStorageActionResult.ok(
            mountPoint: match?.group(1)?.trim(),
            message: out.isEmpty ? 'Mounted ${volume.name}' : out,
          );
        }
        final err = res.stderr.toString().trim();
        return AdwStorageActionResult.error(
          err.isEmpty ? 'Failed to mount ${volume.name}' : err,
        );
      } catch (e) {
        return AdwStorageActionResult.error('Mount failed: $e');
      }
    }
    if (Platform.isWindows && dev.startsWith('wsl:')) {
      final mountPoint = volume.mountPoint;
      if (mountPoint != null && mountPoint.isNotEmpty) {
        return AdwStorageActionResult.ok(mountPoint: mountPoint);
      }
    }
    return const AdwStorageActionResult.unsupported();
  }

  @override
  Future<AdwStorageActionResult> unmountVolume(AdwStorageVolume volume) async {
    if (volume.isSystem) {
      return const AdwStorageActionResult.error('Cannot unmount system volume');
    }
    final dev = volume.devicePath;
    final mountPoint = volume.mountPoint;
    if (Platform.isLinux) {
      if (dev != null && dev.isNotEmpty) {
        try {
          final res = await Process.run(
            'udisksctl',
            ['unmount', '-b', dev, '--no-user-interaction'],
          );
          if (res.exitCode == 0) {
            return AdwStorageActionResult.ok(
              message: 'Unmounted ${volume.name}',
            );
          }
        } catch (_) {}
      }
      if (mountPoint != null && mountPoint.isNotEmpty) {
        try {
          final res = await Process.run('umount', [mountPoint]);
          if (res.exitCode == 0) {
            return AdwStorageActionResult.ok(
              message: 'Unmounted ${volume.name}',
            );
          }
          final err = res.stderr.toString().trim();
          return AdwStorageActionResult.error(
            err.isEmpty ? 'Failed to unmount ${volume.name}' : err,
          );
        } catch (e) {
          return AdwStorageActionResult.error('Unmount failed: $e');
        }
      }
      return const AdwStorageActionResult.error(
          'Missing device or mount point');
    }
    if (Platform.isWindows && dev != null && dev.startsWith('wsl:')) {
      final distro = dev.substring(4).trim();
      if (distro.isEmpty) {
        return const AdwStorageActionResult.error('Invalid WSL distribution');
      }
      try {
        final res = await Process.run('wsl.exe', ['--terminate', distro]);
        if (res.exitCode == 0) {
          return AdwStorageActionResult.ok(message: 'Stopped ${volume.name}');
        }
        final err = res.stderr.toString().trim();
        return AdwStorageActionResult.error(
          err.isEmpty ? 'Failed to stop ${volume.name}' : err,
        );
      } catch (e) {
        return AdwStorageActionResult.error('Failed to stop WSL: $e');
      }
    }
    if (Platform.isMacOS && mountPoint != null && mountPoint.isNotEmpty) {
      try {
        final res = await Process.run('diskutil', ['unmount', mountPoint]);
        if (res.exitCode == 0) {
          return AdwStorageActionResult.ok(message: 'Unmounted ${volume.name}');
        }
        return AdwStorageActionResult.error(res.stderr.toString().trim());
      } catch (e) {
        return AdwStorageActionResult.error('Unmount failed: $e');
      }
    }
    return const AdwStorageActionResult.unsupported();
  }

  @override
  Future<AdwStorageActionResult> ejectVolume(AdwStorageVolume volume) async {
    if (!volume.isRemovable) {
      return const AdwStorageActionResult.error('Volume is not removable');
    }
    if (Platform.isLinux) {
      bool didUnmount = false;
      if (volume.isMounted) {
        final unmounted = await unmountVolume(volume);
        if (!unmounted.success) return unmounted;
        didUnmount = true;
      }
      final dev = volume.devicePath;
      if (dev == null || dev.isEmpty) {
        return AdwStorageActionResult.ok(message: 'Ejected ${volume.name}');
      }
      try {
        if (volume.kind == AdwStorageVolumeKind.optical) {
          final res = await Process.run('eject', [dev]);
          if (res.exitCode == 0) {
            return AdwStorageActionResult.ok(message: 'Ejected ${volume.name}');
          }
        }
        final res = await Process.run(
          'udisksctl',
          ['power-off', '-b', dev, '--no-user-interaction'],
          environment: _cLocaleEnv,
        );
        if (res.exitCode == 0) {
          return AdwStorageActionResult.ok(message: 'Ejected ${volume.name}');
        }
        final err = res.stderr.toString().trim();
        final errLower = err.toLowerCase();
        if (didUnmount &&
            (errLower.contains('no usb device') ||
                errLower.contains('not supported') ||
                errLower.contains('cannot power off') ||
                errLower.contains('drive is not removable'))) {
          return AdwStorageActionResult.ok(
            message: 'Unmounted ${volume.name}',
          );
        }
        return AdwStorageActionResult.error(
          err.isEmpty ? 'Failed to eject ${volume.name}' : err,
        );
      } catch (e) {
        return AdwStorageActionResult.error('Eject failed: $e');
      }
    }
    if (Platform.isWindows) {
      final driveId = volume.mountPoint ?? volume.devicePath ?? volume.id;
      final letter = driveId.replaceAll('\\', '').trim().toUpperCase();
      if (!RegExp(r'^[A-Za-z]:$').hasMatch(letter)) {
        return AdwStorageActionResult.error(
          'Invalid drive identifier for ${volume.name}',
        );
      }
      try {
        final res = await Process.run(
          'powershell',
          [
            '-NoProfile',
            '-NonInteractive',
            '-Command',
            r"$ErrorActionPreference = 'Stop'; "
                "\$item = (New-Object -ComObject Shell.Application).Namespace(17).ParseName('$letter'); "
                r"if ($null -eq $item) { throw 'Drive not found'; } "
                r"$item.InvokeVerb('Eject')",
          ],
        );
        if (res.exitCode == 0) {
          return AdwStorageActionResult.ok(message: 'Ejected ${volume.name}');
        }
        final err = res.stderr.toString().trim();
        return AdwStorageActionResult.error(
          err.isEmpty ? 'Failed to eject ${volume.name}' : err,
        );
      } catch (e) {
        return AdwStorageActionResult.error('Eject failed: $e');
      }
    }
    if (Platform.isMacOS) {
      final target = volume.mountPoint ?? volume.devicePath;
      if (target == null || target.isEmpty) {
        return const AdwStorageActionResult.error('Missing volume target');
      }
      try {
        final res = await Process.run('diskutil', ['eject', target]);
        if (res.exitCode == 0) {
          return AdwStorageActionResult.ok(message: 'Ejected ${volume.name}');
        }
        return AdwStorageActionResult.error(res.stderr.toString().trim());
      } catch (e) {
        return AdwStorageActionResult.error('Eject failed: $e');
      }
    }
    return const AdwStorageActionResult.unsupported();
  }

  @override
  Stream<List<AdwStorageVolume>> watchVolumes({
    Duration pollInterval = const Duration(seconds: 3),
  }) {
    late final StreamController<List<AdwStorageVolume>> controller;
    Timer? timer;
    List<AdwStorageVolume>? last;
    String? lastWindowsDriveMask;
    DateTime? lastWindowsFullRefresh;
    bool busy = false;

    String probeWindowsDriveMask() {
      final buf = StringBuffer();
      for (var code = 65; code <= 90; code++) {
        final letter = String.fromCharCode(code);
        try {
          if (Directory('$letter:\\').existsSync()) {
            buf.write(letter);
          }
        } catch (_) {}
      }
      return buf.toString();
    }

    Future<void> poll() async {
      if (busy || controller.isClosed) return;
      busy = true;
      try {
        if (Platform.isWindows && last != null) {
          final now = DateTime.now();
          final driveMask = probeWindowsDriveMask();
          final stale = lastWindowsFullRefresh == null ||
              now.difference(lastWindowsFullRefresh!) >=
                  const Duration(seconds: 30);
          if (driveMask == lastWindowsDriveMask && !stale) {
            return;
          }
          lastWindowsDriveMask = driveMask;
          lastWindowsFullRefresh = now;
        } else if (Platform.isWindows) {
          lastWindowsDriveMask = probeWindowsDriveMask();
          lastWindowsFullRefresh = DateTime.now();
        }
        final next = await listVolumes();
        if (!controller.isClosed && (last == null || !listEquals(last, next))) {
          last = next;
          controller.add(next);
        }
      } finally {
        busy = false;
      }
    }

    controller = StreamController<List<AdwStorageVolume>>(
      onListen: () {
        unawaited(poll());
        timer = Timer.periodic(pollInterval, (_) => unawaited(poll()));
      },
      onCancel: () {
        timer?.cancel();
        timer = null;
      },
    );
    return controller.stream;
  }

  Future<List<AdwStorageVolume>> _listLinuxVolumes() async {
    try {
      final res = await Process.run('lsblk', [
        '-J',
        '-b',
        '-o',
        'NAME,KNAME,PATH,LABEL,FSTYPE,SIZE,FSSIZE,FSAVAIL,MOUNTPOINT,MOUNTPOINTS,RM,HOTPLUG,RO,TYPE,TRAN,MODEL',
      ]);
      if (res.exitCode == 0) {
        final decoded = jsonDecode(res.stdout.toString());
        if (decoded is Map<String, dynamic>) {
          final blockdevices = decoded['blockdevices'];
          if (blockdevices is List) {
            final volumes = <AdwStorageVolume>[];
            void visit(
              Map<String, dynamic> node, {
              bool parentRemovable = false,
              String? parentTran,
              String? parentModel,
            }) {
              final type = (node['type'] ?? '').toString();
              final name = (node['name'] ?? '').toString();
              if (name.startsWith('loop') || name.startsWith('zram')) {
                return;
              }
              final rm = _asBool(node['rm']) ||
                  _asBool(node['hotplug']) ||
                  parentRemovable;
              final tran = (node['tran'] ?? parentTran ?? '').toString();
              final model =
                  (node['model'] ?? parentModel ?? '').toString().trim();
              final fstype = (node['fstype'] ?? '').toString();
              final children = node['children'];

              String? mountPoint = node['mountpoint']?.toString();
              if ((mountPoint == null || mountPoint.isEmpty) &&
                  node['mountpoints'] is List) {
                for (final mp in node['mountpoints'] as List) {
                  final s = mp?.toString() ?? '';
                  if (s.isNotEmpty) {
                    mountPoint = s;
                    break;
                  }
                }
              }

              final skipMount = mountPoint == '[SWAP]' ||
                  mountPoint == '/boot/efi' ||
                  mountPoint == '/boot' ||
                  (mountPoint != null && mountPoint.startsWith('/snap/'));

              final isLeafOrMountable = (type == 'part' ||
                      type == 'rom' ||
                      type == 'crypt' ||
                      (type == 'disk' &&
                          (children is! List || children.isEmpty))) &&
                  fstype != 'swap' &&
                  !skipMount &&
                  (fstype.isNotEmpty ||
                      (mountPoint != null && mountPoint.isNotEmpty));

              if (isLeafOrMountable) {
                final total = _asInt(node['fssize']) > 0
                    ? _asInt(node['fssize'])
                    : _asInt(node['size']);
                final free = _asInt(node['fsavail']);
                final isOptical = type == 'rom';
                final isRemovable =
                    rm || tran == 'usb' || tran == 'mmc' || isOptical;
                final isSystem = mountPoint == '/' || mountPoint == '/home';
                final label = (node['label'] ?? '').toString().trim();
                final displayName = label.isNotEmpty
                    ? label
                    : (mountPoint == '/'
                        ? 'System'
                        : (model.isNotEmpty ? model : name));
                final devPath = (node['path'] ?? '/dev/$name').toString();

                volumes.add(
                  AdwStorageVolume(
                    id: devPath,
                    name: displayName,
                    devicePath: devPath,
                    mountPoint: (mountPoint != null && mountPoint.isNotEmpty)
                        ? mountPoint
                        : null,
                    fileSystem: fstype.isEmpty ? null : fstype,
                    kind: isOptical
                        ? AdwStorageVolumeKind.optical
                        : (isRemovable
                            ? AdwStorageVolumeKind.removable
                            : AdwStorageVolumeKind.internal),
                    isMounted: mountPoint != null && mountPoint.isNotEmpty,
                    isRemovable: isRemovable,
                    isReadOnly: _asBool(node['ro']) || isOptical,
                    isSystem: isSystem,
                    totalBytes: total,
                    freeBytes: free,
                  ),
                );
              }

              if (children is List) {
                for (final child in children) {
                  if (child is Map<String, dynamic>) {
                    visit(
                      child,
                      parentRemovable: rm,
                      parentTran: tran.isEmpty ? null : tran,
                      parentModel: model.isEmpty ? null : model,
                    );
                  }
                }
              }
            }

            for (final dev in blockdevices) {
              if (dev is Map<String, dynamic>) {
                visit(dev);
              }
            }
            return volumes;
          }
        }
      }
    } catch (_) {}

    return _listDfFallback();
  }

  Future<List<AdwStorageVolume>> _listDfFallback() async {
    final res = await Process.run('df', ['-B1', '-P', '-T']);
    if (res.exitCode != 0) return const [];
    final lines = const LineSplitter().convert(res.stdout.toString());
    final volumes = <AdwStorageVolume>[];
    for (final line in lines.skip(1)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 7) continue;
      final dev = parts[0];
      final fs = parts[1];
      if (!dev.startsWith('/dev/') || dev.startsWith('/dev/loop')) continue;
      final total = int.tryParse(parts[2]) ?? 0;
      final free = int.tryParse(parts[4]) ?? 0;
      final mountPoint = parts.sublist(6).join(' ');
      if (mountPoint.startsWith('/boot') || mountPoint.startsWith('/snap/')) {
        continue;
      }
      final isRemovable = mountPoint.startsWith('/media/') ||
          mountPoint.startsWith('/run/media/');
      volumes.add(
        AdwStorageVolume(
          id: dev,
          name: mountPoint == '/' ? 'System' : mountPoint.split('/').last,
          devicePath: dev,
          mountPoint: mountPoint,
          fileSystem: fs,
          kind: isRemovable
              ? AdwStorageVolumeKind.removable
              : AdwStorageVolumeKind.internal,
          isMounted: true,
          isRemovable: isRemovable,
          isSystem: mountPoint == '/' || mountPoint == '/home',
          totalBytes: total,
          freeBytes: free,
        ),
      );
    }
    return volumes;
  }

  Future<List<AdwStorageVolume>> _listWindowsVolumes() async {
    final res = await Process.run(
      'powershell',
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        'Get-CimInstance Win32_LogicalDisk | Select-Object DeviceID,VolumeName,FileSystem,Size,FreeSpace,DriveType | ConvertTo-Json -Compress',
      ],
    );
    if (res.exitCode != 0) return const [];
    final raw = res.stdout.toString().trim();
    if (raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    final items = decoded is List ? decoded : [decoded];
    final volumes = <AdwStorageVolume>[];
    for (final item in items) {
      if (item is! Map<String, dynamic>) continue;
      final deviceId = (item['DeviceID'] ?? '').toString();
      if (deviceId.isEmpty) continue;
      final driveType = _asInt(item['DriveType']);
      final volumeName = (item['VolumeName'] ?? '').toString().trim();
      final fs = (item['FileSystem'] ?? '').toString();
      final total = _asInt(item['Size']);
      final free = _asInt(item['FreeSpace']);
      final mountPoint = '$deviceId\\';
      final kind = switch (driveType) {
        2 => AdwStorageVolumeKind.removable,
        4 => AdwStorageVolumeKind.network,
        5 => AdwStorageVolumeKind.optical,
        _ => AdwStorageVolumeKind.internal,
      };
      final isRemovable = driveType == 2 || driveType == 5;
      volumes.add(
        AdwStorageVolume(
          id: deviceId,
          name: volumeName.isNotEmpty ? '$volumeName ($deviceId)' : deviceId,
          devicePath: deviceId,
          mountPoint: mountPoint,
          fileSystem: fs.isEmpty ? null : fs,
          kind: kind,
          isMounted: total > 0 || driveType == 3,
          isRemovable: isRemovable,
          isSystem: deviceId.toUpperCase() == 'C:',
          totalBytes: total,
          freeBytes: free,
        ),
      );
    }
    volumes.addAll(await _listWslVolumes());
    return volumes;
  }

  Future<List<AdwStorageVolume>> _listWslVolumes() async {
    try {
      final listRes = await Process.run(
        'wsl.exe',
        ['-l', '-q'],
        stdoutEncoding: null,
      );
      if (listRes.exitCode != 0) return const [];
      final rawBytes = listRes.stdout;
      if (rawBytes is! List<int> || rawBytes.isEmpty) return const [];
      final distros = _decodeWslLines(rawBytes);
      if (distros.isEmpty) return const [];

      final running = <String>{};
      try {
        final runRes = await Process.run(
          'wsl.exe',
          ['-l', '-q', '--running'],
          stdoutEncoding: null,
        );
        if (runRes.exitCode == 0 && runRes.stdout is List<int>) {
          for (final name in _decodeWslLines(runRes.stdout as List<int>)) {
            running.add(name.toLowerCase());
          }
        }
      } catch (_) {}

      final volumes = <AdwStorageVolume>[];
      for (final distro in distros) {
        if (distro.toLowerCase() == 'docker-desktop-data') continue;
        final isRunning = running.contains(distro.toLowerCase());
        volumes.add(
          AdwStorageVolume(
            id: 'wsl:$distro',
            name: '$distro (WSL)',
            devicePath: 'wsl:$distro',
            mountPoint: '\\\\wsl.localhost\\$distro\\',
            fileSystem: 'WSL',
            kind: AdwStorageVolumeKind.virtual,
            isMounted: isRunning,
            isRemovable: false,
            isSystem: false,
          ),
        );
      }
      return volumes;
    } catch (_) {
      return const [];
    }
  }

  static List<String> _decodeWslLines(List<int> bytes) {
    if (bytes.isEmpty) return const [];
    String decoded;
    final hasBom = bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE;
    final looksUtf16 = hasBom || bytes.contains(0);
    if (looksUtf16) {
      final offset = hasBom ? 2 : 0;
      final evenLen = (bytes.length - offset) & ~1;
      final data = ByteData.sublistView(
        Uint8List.fromList(bytes),
        offset,
        offset + evenLen,
      );
      final units = List<int>.generate(
        evenLen ~/ 2,
        (i) => data.getUint16(i * 2, Endian.little),
        growable: false,
      );
      decoded = String.fromCharCodes(units);
    } else {
      decoded = utf8.decode(bytes, allowMalformed: true);
    }
    return const LineSplitter()
        .convert(decoded)
        .map((line) =>
            line.replaceAll('\uFEFF', '').replaceAll('\x00', '').trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  Future<List<AdwStorageVolume>> _listMacVolumes() async {
    final res = await Process.run('df', ['-kP']);
    if (res.exitCode != 0) return const [];
    final lines = const LineSplitter().convert(res.stdout.toString());
    final volumes = <AdwStorageVolume>[];
    for (final line in lines.skip(1)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 6) continue;
      final dev = parts[0];
      if (!dev.startsWith('/dev/')) continue;
      final total = (int.tryParse(parts[1]) ?? 0) * 1024;
      final free = (int.tryParse(parts[3]) ?? 0) * 1024;
      final mountPoint = parts.sublist(5).join(' ');
      if (mountPoint != '/' && !mountPoint.startsWith('/Volumes/')) continue;
      final isRemovable = mountPoint.startsWith('/Volumes/');
      volumes.add(
        AdwStorageVolume(
          id: dev,
          name: mountPoint == '/' ? 'Macintosh HD' : mountPoint.split('/').last,
          devicePath: dev,
          mountPoint: mountPoint,
          kind: isRemovable
              ? AdwStorageVolumeKind.removable
              : AdwStorageVolumeKind.internal,
          isMounted: true,
          isRemovable: isRemovable,
          isSystem: mountPoint == '/',
          totalBytes: total,
          freeBytes: free,
        ),
      );
    }
    return volumes;
  }

  Future<List<AdwStorageVolume>> _listAndroidVolumes() async {
    final res = await Process.run('df', ['-k']);
    if (res.exitCode != 0) return const [];
    final lines = const LineSplitter().convert(res.stdout.toString());
    final volumes = <AdwStorageVolume>[];
    for (final line in lines.skip(1)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 6) continue;
      final mountPoint = parts.sublist(5).join(' ');
      final isInternal = mountPoint == '/storage/emulated/0';
      final isExternal = mountPoint.startsWith('/storage/') &&
          !isInternal &&
          mountPoint != '/storage/self';
      if (!isInternal && !isExternal) continue;
      final total = (int.tryParse(parts[1]) ?? 0) * 1024;
      final free = (int.tryParse(parts[3]) ?? 0) * 1024;
      volumes.add(
        AdwStorageVolume(
          id: mountPoint,
          name: isInternal ? 'Internal Storage' : mountPoint.split('/').last,
          devicePath: parts[0],
          mountPoint: mountPoint,
          kind: isExternal
              ? AdwStorageVolumeKind.removable
              : AdwStorageVolumeKind.internal,
          isMounted: true,
          isRemovable: isExternal,
          isSystem: isInternal,
          totalBytes: total,
          freeBytes: free,
        ),
      );
    }
    return volumes;
  }

  static bool _asBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      return value == '1' || value.toLowerCase() == 'true';
    }
    return false;
  }

  static int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
