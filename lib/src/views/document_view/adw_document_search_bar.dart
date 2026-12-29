import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_document_view_config.dart';
import 'adw_document_view_controller.dart';
import 'adw_document_view_scope.dart';

/// Collapsible search bar for [AdwDocumentView].
///
/// {@category Universal Views}
class AdwDocumentSearchBar extends StatefulWidget {
  final AdwDocumentViewController? controller;
  final AdwDocumentViewConfig? config;
  final Widget? child;
  final bool showResults;
  final List<AdwSearchResult>? results;
  final WidgetBuilder? resultsBuilder;
  final String? resultsTitle;
  final String? emptyResultsText;
  final String? emptyQueryText;

  const AdwDocumentSearchBar({
    super.key,
    this.controller,
    this.config,
    this.child,
    this.showResults = false,
    this.results,
    this.resultsBuilder,
    this.resultsTitle,
    this.emptyResultsText,
    this.emptyQueryText,
  });

  @override
  State<AdwDocumentSearchBar> createState() => _AdwDocumentSearchBarState();
}

class _AdwDocumentSearchBarState extends State<AdwDocumentSearchBar> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  AdwDocumentViewController? _boundController;

  void _bind(AdwDocumentViewController controller) {
    if (identical(_boundController, controller)) return;
    _boundController?.removeListener(_syncTextFromController);
    _boundController = controller;
    controller.addListener(_syncTextFromController);
    _syncTextFromController();
  }

  void _syncTextFromController() {
    final ctrl = _boundController;
    if (ctrl == null) return;
    if (_textController.text != ctrl.searchQuery) {
      _textController.value = TextEditingValue(
        text: ctrl.searchQuery,
        selection: TextSelection.collapsed(offset: ctrl.searchQuery.length),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AdwDocumentViewScope.maybeOf(context);
    final controller = widget.controller ?? scope?.controller;
    if (controller != null) {
      _bind(controller);
    }
  }

  @override
  void didUpdateWidget(covariant AdwDocumentSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      final scope = AdwDocumentViewScope.maybeOf(context);
      final controller = widget.controller ?? scope?.controller;
      if (controller != null) {
        _bind(controller);
      }
    }
  }

  @override
  void dispose() {
    _boundController?.removeListener(_syncTextFromController);
    _boundController = null;
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwDocumentViewScope.maybeOf(context);
    final effectiveController = widget.controller ?? scope!.controller;
    final effectiveConfig =
        widget.config ?? scope?.config ?? const AdwDocumentViewConfig();
    final theme = AdwTheme.of(context);

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        final searchBar = AdwSearchBar(
          revealed: effectiveController.searchOpen,
          controller: _textController,
          focusNode: _focusNode,
          maxWidth: 560,
          placeholder: effectiveConfig.labels.searchPlaceholder,
          onChanged: effectiveController.setSearchQuery,
          onClose: () {
            _textController.clear();
            effectiveController.setSearchOpen(false);
          },
          trailing: effectiveController.searchQuery.isNotEmpty
              ? Text(
                  '${effectiveController.matchCount} ${effectiveConfig.labels.matchesLabel}',
                  style: theme.typography.caption.copyWith(
                    color: theme.colors.windowForeground.withValues(
                      alpha: 0.65,
                    ),
                  ),
                )
              : null,
        );

        if (widget.child == null) {
          return searchBar;
        }

        final isShowingResults =
            widget.showResults && effectiveController.searchOpen;
        final Widget body;
        if (!isShowingResults) {
          body = widget.child!;
        } else if (widget.resultsBuilder != null) {
          body = widget.resultsBuilder!(context);
        } else {
          body = AdwSearchResultsView(
            query: effectiveController.searchQuery,
            results: widget.results ?? const <AdwSearchResult>[],
            resultsTitle: widget.resultsTitle ??
                effectiveConfig.labels.searchResultsTitle,
            emptyResultsText: widget.emptyResultsText ??
                effectiveConfig.labels.noSearchResults,
            emptyQueryText: widget.emptyQueryText ??
                effectiveConfig.labels.searchEmptyQuery,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            searchBar,
            Expanded(child: body),
          ],
        );
      },
    );
  }
}
