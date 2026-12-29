import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_document_item.dart';
import 'adw_document_view_config.dart';
import 'adw_document_view_scope.dart';

/// Standalone interactive page canvas for paginated documents (e.g. PDF or
/// image-based documents), backed by [AdwZoomView] for pinch-to-zoom, pan, and
/// mouse-wheel zoom gestures.
///
/// {@category Universal Views}
class AdwDocumentPageCanvas extends StatelessWidget {
  final List<AdwDocumentPage>? pages;
  final int? currentPageIndex;
  final AdwZoomController? zoomController;
  final bool? enableZoomGestures;
  final double? maxPageWidth;
  final EdgeInsetsGeometry padding;
  final Widget Function(BuildContext context, AdwDocumentPage page, int index)?
      pageBuilder;

  const AdwDocumentPageCanvas({
    super.key,
    this.pages,
    this.currentPageIndex,
    this.zoomController,
    this.enableZoomGestures,
    this.maxPageWidth,
    this.padding = const EdgeInsets.all(24),
    this.pageBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdwDocumentViewScope.maybeOf(context);
    final controller = scope?.controller;
    final config = scope?.config ?? const AdwDocumentViewConfig();

    Widget buildCanvas() {
      final effectivePages =
          pages ?? controller?.pages ?? const <AdwDocumentPage>[];
      if (effectivePages.isEmpty) {
        return const SizedBox.shrink();
      }
      final rawIndex = currentPageIndex ?? controller?.currentPageIndex ?? 0;
      final index = rawIndex.clamp(0, effectivePages.length - 1);
      final page = effectivePages[index];
      final effectiveZoomController =
          zoomController ?? controller?.pageZoomController;
      final effectiveEnableZoom =
          enableZoomGestures ?? config.enablePageZoomGestures;
      final effectiveMaxWidth = maxPageWidth ?? config.maxPageWidth;
      final theme = AdwTheme.of(context);

      final Widget pageContent = pageBuilder?.call(context, page, index) ??
          page.content ??
          (page.image != null
              ? Image(image: page.image!, fit: BoxFit.contain)
              : Center(
                  child: Text(
                    page.label ??
                        '${config.labels.pageLabelPrefix} ${page.pageNumber}',
                    style: theme.typography.title4,
                  ),
                ));

      final Widget pageCard = Padding(
        padding: padding,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: effectiveMaxWidth),
            child: AspectRatio(
              aspectRatio: page.aspectRatio,
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colors.cardBackground,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: theme.colors.borderColor),
                ),
                clipBehavior: Clip.antiAlias,
                child: pageContent,
              ),
            ),
          ),
        ),
      );

      if (!effectiveEnableZoom) {
        return pageCard;
      }

      return AdwZoomView(
        controller: effectiveZoomController,
        minZoom: config.minPageZoom,
        maxZoom: config.maxPageZoom,
        child: pageCard,
      );
    }

    if (controller == null) {
      return buildCanvas();
    }

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => buildCanvas(),
    );
  }
}
