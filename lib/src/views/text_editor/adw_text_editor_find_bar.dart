import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'adw_text_editor_config.dart';
import 'adw_text_editor_controller.dart';
import 'adw_text_editor_scope.dart';

/// Atomic revealable Find & Replace bar for [AdwTextEditorView].
///
/// {@category Universal Views}
class AdwTextEditorFindBar extends StatefulWidget {
  final AdwTextEditorController? controller;
  final AdwTextEditorConfig? config;

  const AdwTextEditorFindBar({
    super.key,
    this.controller,
    this.config,
  });

  @override
  State<AdwTextEditorFindBar> createState() => _AdwTextEditorFindBarState();
}

class _AdwTextEditorFindBarState extends State<AdwTextEditorFindBar>
    with SingleTickerProviderStateMixin {
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final FocusNode _findFocusNode = FocusNode();
  late final AnimationController _revealController;
  late final Animation<double> _revealAnimation;
  AdwTextEditorController? _boundController;
  AdwTextDocumentTab? _boundTab;
  bool _wasVisible = false;

  @override
  void initState() {
    super.initState();
    _revealController = AnimationController(
      vsync: this,
      duration: AdwCurves.shortDuration,
    );
    _revealAnimation = CurvedAnimation(
      parent: _revealController,
      curve: AdwCurves.standard,
    );
  }

  void _bind(AdwTextEditorController controller) {
    if (!identical(_boundController, controller)) {
      _boundController?.removeListener(_onEditorControllerChanged);
      _boundController = controller;
      controller.addListener(_onEditorControllerChanged);
    }
    _bindTab(controller.activeTab);
  }

  void _bindTab(AdwTextDocumentTab? tab) {
    if (identical(_boundTab, tab)) return;
    _boundTab?.removeListener(_onTabChanged);
    _boundTab = tab;
    tab?.addListener(_onTabChanged);
    if (tab != null) {
      _syncFromTab(tab);
    } else if (_wasVisible) {
      _wasVisible = false;
      _revealController.value = 0.0;
    }
  }

  void _onEditorControllerChanged() {
    if (!mounted) return;
    final ctrl = _boundController;
    if (ctrl == null) return;
    final prevTab = _boundTab;
    _bindTab(ctrl.activeTab);
    if (!identical(prevTab, _boundTab)) {
      setState(() {});
    }
  }

  void _onTabChanged() {
    if (!mounted) return;
    final tab = _boundTab;
    if (tab == null) return;
    _syncFromTab(tab);
    setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AdwTextEditorScope.maybeOf(context);
    final controller = widget.controller ?? scope?.controller;
    if (controller != null) {
      _bind(controller);
    }
  }

  @override
  void didUpdateWidget(covariant AdwTextEditorFindBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      final scope = AdwTextEditorScope.maybeOf(context);
      final controller = widget.controller ?? scope?.controller;
      if (controller != null) {
        _bind(controller);
      }
    }
  }

  @override
  void dispose() {
    _boundTab?.removeListener(_onTabChanged);
    _boundTab = null;
    _boundController?.removeListener(_onEditorControllerChanged);
    _boundController = null;
    _revealController.dispose();
    _findController.dispose();
    _replaceController.dispose();
    _findFocusNode.dispose();
    super.dispose();
  }

  void _syncFromTab(AdwTextDocumentTab tab) {
    if (_findController.text != tab.searchQuery) {
      _findController.value = TextEditingValue(
        text: tab.searchQuery,
        selection: TextSelection.collapsed(offset: tab.searchQuery.length),
      );
    }
    if (_replaceController.text != tab.replaceQuery) {
      _replaceController.value = TextEditingValue(
        text: tab.replaceQuery,
        selection: TextSelection.collapsed(offset: tab.replaceQuery.length),
      );
    }
    if (!_wasVisible && tab.findBarVisible) {
      _wasVisible = true;
      final duration = AdwCurves.resolve(context, AdwCurves.shortDuration);
      if (duration == Duration.zero) {
        _revealController.value = 1.0;
      } else {
        _revealController.duration = duration;
        _revealController.forward();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && tab.findBarVisible) {
          _findFocusNode.requestFocus();
        }
      });
    } else if (_wasVisible && !tab.findBarVisible) {
      _wasVisible = false;
      final duration = AdwCurves.resolve(context, AdwCurves.shortDuration);
      if (duration == Duration.zero) {
        _revealController.value = 0.0;
      } else {
        _revealController.duration = duration;
        _revealController.reverse();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwTextEditorScope.maybeOf(context);
    final controller = widget.controller ?? scope!.controller;
    final config =
        widget.config ?? scope?.config ?? const AdwTextEditorConfig();
    final activeTab = controller.activeTab;
    if (activeTab == null) return const SizedBox.shrink();

    final theme = AdwTheme.of(context);
    final icons = config.icons;
    final matches = activeTab.searchMatches;
    final matchText = activeTab.searchQuery.isEmpty
        ? ''
        : (matches.isEmpty
            ? 'No results'
            : '${activeTab.activeMatchIndex + 1} of ${matches.length}');

    final isBottom = config.findBarPosition == AdwFindBarPosition.bottom;
    return ExcludeFocus(
      excluding: !activeTab.findBarVisible,
      child: ExcludeSemantics(
        excluding: !activeTab.findBarVisible,
        child: ClipRect(
          child: SizeTransition(
            sizeFactor: _revealAnimation,
            axis: Axis.vertical,
            alignment: isBottom ? Alignment.topCenter : Alignment.bottomCenter,
            child: Focus(
              onKeyEvent: (node, event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.escape) {
                  activeTab.closeFind();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12.0,
                  vertical: 8.0,
                ),
                decoration: BoxDecoration(
                  color: theme.colors.headerBarBackground,
                  border: config.findBarPosition == AdwFindBarPosition.bottom
                      ? Border(
                          top: BorderSide(
                            color: theme.colors.borderColor,
                            width: 1.0,
                          ),
                        )
                      : Border(
                          bottom: BorderSide(
                            color: theme.colors.borderColor,
                            width: 1.0,
                          ),
                        ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: AdwEntry(
                            controller: _findController,
                            focusNode: _findFocusNode,
                            placeholder: config.labels.findPlaceholder,
                            prefix: icons.resolveSearch(context),
                            suffix: matchText.isEmpty
                                ? null
                                : Text(
                                    matchText,
                                    style: theme.typography.caption.copyWith(
                                      color: theme.colors.secondaryForeground,
                                    ),
                                  ),
                            onChanged: activeTab.setSearchQuery,
                            onSubmitted: (_) {
                              if (HardwareKeyboard.instance.isShiftPressed) {
                                activeTab.findPrevious();
                              } else {
                                activeTab.findNext();
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 6.0),
                        AdwLinkedBox(
                          children: [
                            AdwButton.flat(
                              onPressed: matches.isEmpty
                                  ? null
                                  : activeTab.findPrevious,
                              child: icons.resolvePreviousMatch(context),
                            ),
                            AdwButton.flat(
                              onPressed:
                                  matches.isEmpty ? null : activeTab.findNext,
                              child: icons.resolveNextMatch(context),
                            ),
                          ],
                        ),
                        const SizedBox(width: 6.0),
                        AdwButton.flat(
                          isChecked: activeTab.caseSensitive,
                          onPressed: () => activeTab
                              .setCaseSensitive(!activeTab.caseSensitive),
                          child: Text(
                            'Aa',
                            style: theme.typography.captionHeading.copyWith(
                              color: theme.colors.windowForeground,
                            ),
                          ),
                        ),
                        if (!config.readOnly) ...[
                          const SizedBox(width: 4.0),
                          AdwButton.flat(
                            isChecked: activeTab.replaceVisible,
                            onPressed: activeTab.toggleReplaceVisible,
                            child: icons.resolveReplace(context),
                          ),
                        ],
                        const SizedBox(width: 4.0),
                        AdwButton.flat(
                          onPressed: activeTab.closeFind,
                          child: icons.resolveClose(context),
                        ),
                      ],
                    ),
                    if (activeTab.replaceVisible && !config.readOnly) ...[
                      const SizedBox(height: 6.0),
                      Row(
                        children: [
                          Expanded(
                            child: AdwEntry(
                              controller: _replaceController,
                              placeholder: config.labels.replacePlaceholder,
                              onChanged: activeTab.setReplaceQuery,
                              onSubmitted: (_) => activeTab.replaceCurrent(),
                            ),
                          ),
                          const SizedBox(width: 6.0),
                          AdwButton.flat(
                            onPressed: matches.isEmpty
                                ? null
                                : activeTab.replaceCurrent,
                            child: Text(config.labels.replaceLabel),
                          ),
                          const SizedBox(width: 4.0),
                          AdwButton.flat(
                            onPressed:
                                matches.isEmpty ? null : activeTab.replaceAll,
                            child: Text(config.labels.replaceAllLabel),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
