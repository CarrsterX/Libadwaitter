import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_image_viewer_config.dart';
import 'adw_image_viewer_controller.dart';
import 'adw_image_viewer_scope.dart';

/// Atomic properties inspector panel for [AdwImageViewer].
///
/// {@category Universal Views}
class AdwImagePropertiesPanel extends StatefulWidget {
  final AdwImageViewerController? controller;

  const AdwImagePropertiesPanel({super.key, this.controller});

  @override
  State<AdwImagePropertiesPanel> createState() =>
      _AdwImagePropertiesPanelState();
}

class _AdwImagePropertiesPanelState extends State<AdwImagePropertiesPanel> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwImageViewerScope.maybeOf(context);
    final effectiveController = widget.controller ?? scope!.controller;
    final labels = (scope?.config ?? const AdwImageViewerConfig()).labels;
    final theme = AdwTheme.of(context);

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        final item = effectiveController.currentImage;
        final resolvedSize = effectiveController.resolvedImageSize;
        final width = item?.width ?? resolvedSize?.width.round();
        final height = item?.height ?? resolvedSize?.height.round();
        final format = item?.mimeType ??
            (item != null && item.fileExtension.isNotEmpty
                ? item.fileExtension.toUpperCase()
                : null);

        return item == null
            ? Center(
                child: Text(
                  labels.noImageSelectedLabel,
                  style: theme.typography.body.copyWith(
                    color: theme.colors.secondaryForeground,
                  ),
                ),
              )
            : AdwScrollbar(
                axisDirection: AxisDirection.down,
                controller: _scrollController,
                child: ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16.0),
                  children: [
                    if (item.path != null && item.path!.isNotEmpty) ...[
                      AdwPreferencesGroup(
                        children: [
                          _PropertyRow(
                            label: labels.folderLabel,
                            value: _folderName(item.path!),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16.0),
                    ],
                    AdwPreferencesGroup(
                      children: [
                        _PropertyRow(
                            label: labels.nameLabel, value: item.title),
                        if (width != null && height != null)
                          _PropertyRow(
                            label: labels.imageSizeLabel,
                            value: '$width × $height',
                          ),
                        if (format != null)
                          _PropertyRow(
                            label: labels.imageFormatLabel,
                            value: format,
                          ),
                        if (item.formattedFileSize != null)
                          _PropertyRow(
                            label: labels.fileSizeLabel,
                            value: item.formattedFileSize!,
                          ),
                        _PropertyRow(
                          label: labels.rotationLabel,
                          value: '${effectiveController.rotationDegrees}°',
                        ),
                      ],
                    ),
                    if (item.metadata.isNotEmpty) ...[
                      const SizedBox(height: 16.0),
                      AdwPreferencesGroup(
                        children: [
                          for (final entry in item.metadata.entries)
                            _PropertyRow(label: entry.key, value: entry.value),
                        ],
                      ),
                    ],
                  ],
                ),
              );
      },
    );
  }

  static String _folderName(String path) {
    var normalized = path.replaceAll('\\', '/');
    while (normalized.length > 1 && normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    final idx = normalized.lastIndexOf('/');
    if (idx < 0) return normalized;
    if (idx == 0) return '/';
    final parent = normalized.substring(0, idx);
    final parentIdx = parent.lastIndexOf('/');
    return parentIdx >= 0 ? parent.substring(parentIdx + 1) : parent;
  }
}

class _PropertyRow extends StatelessWidget {
  final String label;
  final String value;

  const _PropertyRow({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: theme.typography.caption.copyWith(
                color: theme.colors.secondaryForeground,
              ),
            ),
            const SizedBox(height: 2.0),
            Text(
              value,
              style: theme.typography.body,
            ),
          ],
        ),
      ),
    );
  }
}
