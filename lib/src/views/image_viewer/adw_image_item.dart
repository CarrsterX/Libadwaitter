import 'package:flutter/widgets.dart';

/// Immutable image entry displayed by [AdwImageViewer].
@immutable
class AdwImageItem {
  final String id;
  final String title;
  final String? path;
  final ImageProvider imageProvider;
  final int? fileSizeBytes;
  final String? mimeType;
  final int? width;
  final int? height;
  final Map<String, String> metadata;

  const AdwImageItem({
    required this.id,
    required this.title,
    this.path,
    required this.imageProvider,
    this.fileSizeBytes,
    this.mimeType,
    this.width,
    this.height,
    this.metadata = const {},
  });

  /// Lowercase file extension without leading dot, or empty string if unknown.
  String get fileExtension {
    final source = path ?? title;
    final dot = source.lastIndexOf('.');
    if (dot < 0 || dot == source.length - 1) return '';
    return source.substring(dot + 1).toLowerCase();
  }

  /// Human-readable file size, or `null` when [fileSizeBytes] is unknown.
  String? get formattedFileSize {
    final bytes = fileSizeBytes;
    if (bytes == null || bytes < 0) return null;
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  AdwImageItem copyWith({
    String? id,
    String? title,
    String? path,
    bool clearPath = false,
    ImageProvider? imageProvider,
    int? fileSizeBytes,
    bool clearFileSizeBytes = false,
    String? mimeType,
    bool clearMimeType = false,
    int? width,
    int? height,
    Map<String, String>? metadata,
  }) {
    return AdwImageItem(
      id: id ?? this.id,
      title: title ?? this.title,
      path: clearPath ? null : (path ?? this.path),
      imageProvider: imageProvider ?? this.imageProvider,
      fileSizeBytes: clearFileSizeBytes
          ? null
          : (fileSizeBytes ?? this.fileSizeBytes),
      mimeType: clearMimeType ? null : (mimeType ?? this.mimeType),
      width: width ?? this.width,
      height: height ?? this.height,
      metadata: metadata ?? this.metadata,
    );
  }
}
