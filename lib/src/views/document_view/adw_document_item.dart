import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

/// Immutable page descriptor displayed in [AdwDocumentSidebar]'s Pages view
/// and [AdwDocumentPageCanvas].
@immutable
class AdwDocumentPage {
  final int pageNumber;
  final String? label;
  final Widget? thumbnail;
  final Widget? content;
  final ImageProvider? image;
  final String? headingId;
  final double aspectRatio;

  const AdwDocumentPage({
    required this.pageNumber,
    this.label,
    this.thumbnail,
    this.content,
    this.image,
    this.headingId,
    this.aspectRatio = 0.707,
  });
}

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
  final List<AdwDocumentPage> pages;
  final List<AdwMarkdownHeading> outline;
  final bool isUnsupportedBinary;
  final String? unsupportedReason;

  const AdwDocumentItem({
    required this.id,
    required this.title,
    this.content = '',
    this.subtitle,
    this.path,
    this.category,
    this.metadata = const {},
    this.pages = const [],
    this.outline = const [],
    this.isUnsupportedBinary = false,
    this.unsupportedReason,
  });

  /// Whether this document provides visual pages ([AdwDocumentPage.content]
  /// or [AdwDocumentPage.image]) for [AdwDocumentPageCanvas].
  bool get hasVisualPages =>
      pages.any((p) => p.content != null || p.image != null);

  AdwDocumentItem copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? content,
    String? path,
    String? category,
    Map<String, String>? metadata,
    List<AdwDocumentPage>? pages,
    List<AdwMarkdownHeading>? outline,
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
      pages: pages ?? this.pages,
      outline: outline ?? this.outline,
      isUnsupportedBinary: isUnsupportedBinary ?? this.isUnsupportedBinary,
      unsupportedReason: unsupportedReason ?? this.unsupportedReason,
    );
  }
}
