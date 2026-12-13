import 'package:flutter/widgets.dart';

/// Immutable document item displayed by [AdwDocumentView].
@immutable
class AdwDocumentItem {
  final String id;
  final String title;
  final String? subtitle;
  final String content;
  final String? path;
  final String? category;
  final Map<String, String> metadata;
  final bool isUnsupportedBinary;
  final String? unsupportedReason;

  const AdwDocumentItem({
    required this.id,
    required this.title,
    required this.content,
    this.subtitle,
    this.path,
    this.category,
    this.metadata = const {},
    this.isUnsupportedBinary = false,
    this.unsupportedReason,
  });

  AdwDocumentItem copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? content,
    String? path,
    String? category,
    Map<String, String>? metadata,
    bool? isUnsupportedBinary,
    String? unsupportedReason,
  }) {
    return AdwDocumentItem(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      content: content ?? this.content,
      path: path ?? this.path,
      category: category ?? this.category,
      metadata: metadata ?? this.metadata,
      isUnsupportedBinary: isUnsupportedBinary ?? this.isUnsupportedBinary,
      unsupportedReason: unsupportedReason ?? this.unsupportedReason,
    );
  }
}
