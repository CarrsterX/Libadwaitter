import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_text_editor_controller.dart';
import 'adw_text_editor_scope.dart';

/// Atomic flat-by-default header bar + inline tab bar for [AdwTextEditorView].
class AdwTextEditorHeaderBar extends StatefulWidget {
  final bool isMobileLayout;
  final Widget? titleWidget;
  final List<Widget> extraStartActions;
  final List<Widget> extraEndActions;

  const AdwTextEditorHeaderBar({
    super.key,
    this.isMobileLayout = false,
    this.titleWidget,
    this.extraStartActions = const [],
    this.extraEndActions = const [],
  });

  @override
  State<AdwTextEditorHeaderBar> createState() => _AdwTextEditorHeaderBarState();
}

class _AdwTextEditorHeaderBarState extends State<AdwTextEditorHeaderBar> {
  final GlobalKey _menuButtonKey = GlobalKey();

  void _showPrimaryMenu(AdwTextEditorScope scope) {
    final anchorContext = _menuButtonKey.currentContext;
    if (anchorContext == null) return;
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;
    final controller = scope.controller;
    final config = scope.config;
    final icons = config.icons;

    showAdwPopover(
      context: anchorContext,
      anchorRect: anchorRect,
      builder: (popoverContext, handle) {
        final theme = AdwTheme.of(popoverContext);
        final shortcutStyle = theme.typography.body.copyWith(
          color: theme.colors.secondaryForeground,
          fontSize: 13.0,
        );

        return ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final zoom = controller.zoomPercent.value;
            return AdwPopoverSurface(
              arrowSide: AdwPopoverArrowSide.top,
              child: SizedBox(
                width: 248,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10.0,
                        vertical: 4.0,
                      ),
                      child: Row(
                        children: [
                          AdwButton.flat(
                            onPressed: zoom <= config.minZoomPercent
                                ? null
                                : controller.zoomOut,
                            child: icons.resolveZoomOut(context),
                          ),
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: controller.resetZoom,
                              child: Center(
                                child: Text(
                                  '$zoom%',
                                  style: theme.typography.body,
                                ),
                              ),
                            ),
                          ),
                          AdwButton.flat(
                            onPressed: zoom >= config.maxZoomPercent
                                ? null
                                : controller.zoomIn,
                            child: icons.resolveZoomIn(context),
                          ),
                        ],
                      ),
                    ),
                    Container(height: 1, color: theme.colors.borderColor),
                    if (config.enableMultipleTabs) ...[
                      AdwPopoverMenuItem(
                        label: 'New Tab',
                        trailing: Text('Ctrl+N', style: shortcutStyle),
                        onTap: () {
                          handle.dismiss();
                          controller.newDocument();
                        },
                      ),
                      AdwPopoverMenuItem(
                        label: 'Show All Tabs',
                        trailing: Text('Shift+Ctrl+O', style: shortcutStyle),
                        onTap: () {
                          handle.dismiss();
                          controller.showAllTabs();
                        },
                      ),
                      Container(height: 1, color: theme.colors.borderColor),
                    ],
                    if (!config.readOnly && config.enablePortalOpenSave)
                      AdwPopoverMenuItem(
                        label: 'Save As…',
                        trailing: Text('Ctrl+Shift+S', style: shortcutStyle),
                        onTap: () {
                          handle.dismiss();
                          controller.saveActiveDocumentAs();
                        },
                      ),
                    if (config.enableFindReplace)
                      AdwPopoverMenuItem(
                        label: 'Find & Replace',
                        trailing: Text('Ctrl+H', style: shortcutStyle),
                        onTap: () {
                          handle.dismiss();
                          controller.activeTab?.openFind(
                            withReplace: !config.readOnly,
                          );
                        },
                      ),
                    Container(height: 1, color: theme.colors.borderColor),
                    _buildToggleMenuItem(
                      context,
                      label: 'Display Line Numbers',
                      checked: controller.showLineNumbers,
                      checkIcon: icons.resolveCheck(context),
                      onTap: controller.toggleLineNumbers,
                    ),
                    _buildToggleMenuItem(
                      context,
                      label: 'Text Wrapping',
                      checked: controller.wordWrap,
                      checkIcon: icons.resolveCheck(context),
                      onTap: controller.toggleWordWrap,
                    ),
                    _buildToggleMenuItem(
                      context,
                      label: 'Highlight Current Line',
                      checked: controller.highlightCurrentLine,
                      checkIcon: icons.resolveCheck(context),
                      onTap: controller.toggleHighlightCurrentLine,
                    ),
                    _buildToggleMenuItem(
                      context,
                      label: 'Display Right Margin',
                      checked: controller.showRightMargin,
                      checkIcon: icons.resolveCheck(context),
                      onTap: controller.toggleRightMargin,
                    ),
                    if (config.extraMenuItems != null) ...[
                      Container(height: 1, color: theme.colors.borderColor),
                      ...config.extraMenuItems!(context, controller, handle),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildToggleMenuItem(
    BuildContext context, {
    required String label,
    required bool checked,
    required Widget checkIcon,
    required VoidCallback onTap,
  }) {
    return AdwPopoverMenuItem(
      label: label,
      trailing: checked ? checkIcon : const SizedBox(width: 16, height: 16),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwTextEditorScope.of(context);
    final controller = scope.controller;
    final activeTab = controller.activeTab;

    if (activeTab != null) {
      return ListenableBuilder(
        listenable: activeTab,
        builder: (context, _) => _buildContent(context, scope, activeTab),
      );
    }
    return _buildContent(context, scope, null);
  }

  Widget _buildContent(
    BuildContext context,
    AdwTextEditorScope scope,
    AdwTextDocumentTab? activeTab,
  ) {
    final controller = scope.controller;
    final config = scope.config;
    final icons = config.icons;
    final splitScope = AdwNavigationSplitViewScope.maybeOf(context);
    final isCollapsed = splitScope?.isCollapsed ?? false;
    final bool hasSubWindow =
        scope.windowHandle != null || scope.onClose != null;
    final bool isNativeSubWindow =
        scope.windowHandle?.windowController != null;
    final VoidCallback? closeAction =
        scope.onClose ?? scope.windowHandle?.close;
    final bool showWindowControls =
        config.showWindowControls ?? (hasSubWindow ? isNativeSubWindow : true);
    final bool showStartWindowControls =
        hasSubWindow ? showWindowControls : isCollapsed;
    final bool showEndWindowControls = showWindowControls;

    return SafeArea(
      top: hasSubWindow && !showWindowControls,
      bottom: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AdwHeaderBar(
            isFlat: true,
            showWindowControls: showWindowControls,
            showStartWindowControls: showStartWindowControls,
            showEndWindowControls: showEndWindowControls,
            start: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasSubWindow &&
                    !showWindowControls &&
                    closeAction != null)
                  AdwButton.flat(
                    onPressed: closeAction,
                    child: icons.resolveBack(context),
                  ),
                if (isCollapsed)
                  AdwButton.flat(
                    onPressed: splitScope?.showSidebarPage,
                    child: icons.resolveSidebar(context),
                  ),
                if (config.enablePortalOpenSave)
                  AdwButton.flat(
                    onPressed: controller.openWithPortal,
                    child: icons.resolveOpen(context),
                  ),
                if (config.enableMultipleTabs)
                  AdwButton.flat(
                    onPressed: () => controller.newDocument(),
                    child: icons.resolveNewTab(context),
                  ),
                ...widget.extraStartActions,
              ],
            ),
            titleWidget: widget.titleWidget ??
                AdwWindowTitle(
                  title: activeTab?.displayTitle ?? config.untitledDocumentPrefix,
                  subtitle: activeTab?.displaySubtitle,
                ),
            end: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!config.readOnly && config.enablePortalOpenSave)
                  (activeTab?.isModified ?? false)
                      ? AdwButton.suggested(
                          onPressed: controller.saveActiveDocument,
                          child: icons.resolveSave(context),
                        )
                      : AdwButton.flat(
                          onPressed: controller.saveActiveDocument,
                          child: icons.resolveSave(context),
                        ),
                if (config.enableFindReplace)
                  (activeTab?.findBarVisible ?? false)
                      ? AdwButton.suggested(
                          onPressed: () {
                            if (activeTab == null) return;
                            if (activeTab.findBarVisible) {
                              activeTab.closeFind();
                            } else {
                              activeTab.openFind();
                            }
                          },
                          child: icons.resolveSearch(context),
                        )
                      : AdwButton.flat(
                          onPressed: () {
                            if (activeTab == null) return;
                            if (activeTab.findBarVisible) {
                              activeTab.closeFind();
                            } else {
                              activeTab.openFind();
                            }
                          },
                          child: icons.resolveSearch(context),
                        ),
                ...widget.extraEndActions,
                AdwButton.flat(
                  key: _menuButtonKey,
                  onPressed: () => _showPrimaryMenu(scope),
                  child: icons.resolveMenu(context),
                ),
              ],
            ),
          ),
          if (!widget.isMobileLayout &&
              config.showTabBar &&
              config.enableMultipleTabs &&
              controller.tabs.length > 1)
            AdwTabBar(
              controller: controller.tabController,
            ),
        ],
      ),
    );
  }
}
