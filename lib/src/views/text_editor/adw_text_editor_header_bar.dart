import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_text_editor_config.dart';
import 'adw_text_editor_controller.dart';
import 'adw_text_editor_scope.dart';

/// Atomic flat-by-default header bar + inline tab bar for [AdwTextEditorView].
///
/// {@category Universal Views}
class AdwTextEditorHeaderBar extends StatefulWidget {
  final AdwTextEditorController? controller;
  final AdwTextEditorConfig? config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final bool isMobileLayout;
  final Widget? titleWidget;
  final List<Widget> extraStartActions;
  final List<Widget> extraEndActions;

  const AdwTextEditorHeaderBar({
    super.key,
    this.controller,
    this.config,
    this.windowHandle,
    this.onClose,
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

  void _showPrimaryMenu(
    AdwTextEditorController controller,
    AdwTextEditorConfig config,
  ) {
    final anchorContext = _menuButtonKey.currentContext;
    if (anchorContext == null) return;
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;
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
                            child: Center(
                              child: AdwButton.flat(
                                height: 30,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                onPressed: controller.resetZoom,
                                child: Text('$zoom%'),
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
                    const AdwPopoverDivider(),
                    if (config.enableMultipleTabs) ...[
                      AdwPopoverMenuItem(
                        label: config.labels.newTabLabel,
                        trailing: Text(
                          adwFormatShortcut('N'),
                          style: shortcutStyle,
                        ),
                        onTap: () {
                          handle.dismiss();
                          controller.newDocument();
                        },
                      ),
                      AdwPopoverMenuItem(
                        label: config.labels.showAllTabsLabel,
                        trailing: Text(
                          adwFormatShortcut('O', shift: true),
                          style: shortcutStyle,
                        ),
                        onTap: () {
                          handle.dismiss();
                          controller.showAllTabs();
                        },
                      ),
                      const AdwPopoverDivider(),
                    ],
                    if (!config.readOnly && config.enablePortalOpenSave)
                      AdwPopoverMenuItem(
                        label: config.labels.saveAsLabel,
                        trailing: Text(
                          adwFormatShortcut('S', shift: true),
                          style: shortcutStyle,
                        ),
                        onTap: () {
                          handle.dismiss();
                          controller.saveActiveDocumentAs();
                        },
                      ),
                    if (config.enableFindReplace)
                      AdwPopoverMenuItem(
                        label: config.labels.findReplaceLabel,
                        trailing: Text(
                          adwFormatShortcut('H'),
                          style: shortcutStyle,
                        ),
                        onTap: () {
                          handle.dismiss();
                          controller.activeTab?.openFind(
                            withReplace: !config.readOnly,
                          );
                        },
                      ),
                    const AdwPopoverDivider(),
                    _buildToggleMenuItem(
                      context,
                      label: config.labels.displayLineNumbersLabel,
                      checked: controller.showLineNumbers,
                      checkIcon: icons.resolveCheck(context),
                      onTap: controller.toggleLineNumbers,
                    ),
                    _buildToggleMenuItem(
                      context,
                      label: config.labels.textWrappingLabel,
                      checked: controller.wordWrap,
                      checkIcon: icons.resolveCheck(context),
                      onTap: controller.toggleWordWrap,
                    ),
                    _buildToggleMenuItem(
                      context,
                      label: config.labels.highlightCurrentLineLabel,
                      checked: controller.highlightCurrentLine,
                      checkIcon: icons.resolveCheck(context),
                      onTap: controller.toggleHighlightCurrentLine,
                    ),
                    _buildToggleMenuItem(
                      context,
                      label: config.labels.displayRightMarginLabel,
                      checked: controller.showRightMargin,
                      checkIcon: icons.resolveCheck(context),
                      onTap: controller.toggleRightMargin,
                    ),
                    if (config.extraMenuItems != null) ...[
                      const AdwPopoverDivider(),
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
    final scope = AdwTextEditorScope.maybeOf(context);
    final controller = widget.controller ?? scope!.controller;
    final config =
        widget.config ?? scope?.config ?? const AdwTextEditorConfig();
    final windowHandle = widget.windowHandle ?? scope?.windowHandle;
    final onClose = widget.onClose ?? scope?.onClose;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final activeTab = controller.activeTab;
        if (activeTab != null) {
          return ListenableBuilder(
            listenable: activeTab,
            builder: (context, _) => _buildContent(
              context,
              controller,
              config,
              windowHandle,
              onClose,
              activeTab,
            ),
          );
        }
        return _buildContent(
          context,
          controller,
          config,
          windowHandle,
          onClose,
          null,
        );
      },
    );
  }

  Widget _buildContent(
    BuildContext context,
    AdwTextEditorController controller,
    AdwTextEditorConfig config,
    AdwSubWindowHandle? windowHandle,
    VoidCallback? onClose,
    AdwTextDocumentTab? activeTab,
  ) {
    final icons = config.icons;
    final splitScope = AdwNavigationSplitViewScope.maybeOf(context);
    final isCollapsed = splitScope?.isCollapsed ?? false;
    final bool hasSubWindow = windowHandle != null || onClose != null;
    final bool isNativeSubWindow = windowHandle?.isNativeWindow ?? false;
    final VoidCallback? closeAction = onClose ?? windowHandle?.close;
    final bool showWindowControls =
        config.showWindowControls ?? (hasSubWindow ? isNativeSubWindow : true);
    final bool showStartWindowControls =
        hasSubWindow ? showWindowControls : isCollapsed;
    final bool showEndWindowControls = showWindowControls;

    return Column(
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
              if (hasSubWindow && !showWindowControls && closeAction != null)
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
              if (config.enableMultipleTabs && !widget.isMobileLayout)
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
                onPressed: () => _showPrimaryMenu(controller, config),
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
    );
  }
}
