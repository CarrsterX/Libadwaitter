import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import 'package:example/app/adwaitter_logo.dart';
import 'package:example/demo_icons.dart';
import 'package:example/l10n/generated/app_localizations.dart';
import 'style_classes_dialogs.dart';

class StyleClassesPage extends StatelessWidget {
  const StyleClassesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.styleClasses, size: 128),
      title: Text(l10n.pageStyleClasses),
      description: Text(l10n.styleClassesDesc),
      child: Center(
        child: Builder(
          builder: (innerContext) => AdwButton.pill(
            onPressed: () => _openStyleDemoDialog(innerContext),
            child: Text(l10n.commonRunDemo),
          ),
        ),
      ),
    );
  }

  void _openStyleDemoDialog(BuildContext context) {
    showAdwDialog<void>(
      context: context,
      builder: (_) => const _StyleDemoDialog(),
    );
  }
}

class _StyleDemoDialog extends StatefulWidget {
  const _StyleDemoDialog();

  @override
  State<_StyleDemoDialog> createState() => _StyleDemoDialogState();
}

class _StyleDemoDialogState extends State<_StyleDemoDialog> {
  bool _osdProgress = false;

  final GlobalKey _openMenuBtnKey = GlobalKey();
  final GlobalKey _moreMenuBtnKey = GlobalKey();
  final GlobalKey _volumeBtnKey = GlobalKey();

  // Interactive demo state
  int _flatToggle = 0;
  int _roundToggle = 0;
  int _osdToggle = 0;
  int _linkedViewToggle = 0;
  bool _regCheck1 = true;
  bool _regCheck2 = false;
  bool _selCheck1 = true;
  bool _selCheck2 = false;
  double _mediaProgress = 0.5;
  final ValueNotifier<double> _volumeNotifier = ValueNotifier<double>(0.0);
  bool _isPlaying = false;
  AdwPopoverHandle? _activePopoverHandle;
  bool _entriesInitialized = false;

  late final TextEditingController _entryRegular = TextEditingController();
  late final TextEditingController _entrySuccess = TextEditingController();
  late final TextEditingController _entryWarning = TextEditingController();
  late final TextEditingController _entryError = TextEditingController();
  late final TextEditingController _linkedEntry1 = TextEditingController();
  late final TextEditingController _linkedEntry2 = TextEditingController();
  late final TextEditingController _streetEntry = TextEditingController();
  late final TextEditingController _cityEntry = TextEditingController();
  late final TextEditingController _provinceEntry = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_entriesInitialized) {
      _entriesInitialized = true;
      final l10n = AppLocalizations.of(context)!;
      _entryRegular.text = l10n.styleClassesRegular;
      _entrySuccess.text = l10n.styleClassesSuccess;
      _entryWarning.text = l10n.styleClassesWarning;
      _entryError.text = l10n.styleClassesError;
    }
  }

  @override
  void dispose() {
    _activePopoverHandle?.dismiss();
    _activePopoverHandle = null;
    _volumeNotifier.dispose();
    _entryRegular.dispose();
    _entrySuccess.dispose();
    _entryWarning.dispose();
    _entryError.dispose();
    _linkedEntry1.dispose();
    _linkedEntry2.dispose();
    _streetEntry.dispose();
    _cityEntry.dispose();
    _provinceEntry.dispose();
    super.dispose();
  }

  void _openStatusPagesDialog(BuildContext context) {
    showAdwDialog<void>(
      context: context,
      builder: (_) => const StatusPageDemoDialog(),
    );
  }

  void _openSidebarDialog(BuildContext context) {
    showAdwDialog<void>(
      context: context,
      builder: (_) => const SidebarDemoDialog(),
    );
  }

  IconData _volumeIcon(double volume) {
    if (volume <= 0.0) return AdwIcons.audio_volume_muted_symbolic;
    if (volume < 0.33) return AdwIcons.audio_volume_low_symbolic;
    if (volume < 0.66) return AdwIcons.audio_volume_medium_symbolic;
    return AdwIcons.audio_volume_high_symbolic;
  }

  void _showVolumePopover() {
    final RenderBox? buttonBox =
        _volumeBtnKey.currentContext?.findRenderObject() as RenderBox?;
    if (buttonBox == null || !buttonBox.hasSize) return;

    _activePopoverHandle?.dismiss();
    _activePopoverHandle = null;

    final Rect anchorRect =
        buttonBox.localToGlobal(Offset.zero) & buttonBox.size;

    late final AdwPopoverHandle handle;
    handle = showAdwPopover(
      context: context,
      anchorRect: anchorRect,
      owner: _volumeBtnKey,
      parentAnchor: AdwPopoverAnchor.bottom,
      childAnchor: AdwPopoverAnchor.top,
      offset: const Offset(0, 4),
      constraints: const BoxConstraints(
        minWidth: 58,
        maxWidth: 64,
        maxHeight: 220,
      ),
      onDismiss: () {
        if (mounted && identical(_activePopoverHandle, handle)) {
          _activePopoverHandle = null;
        }
      },
      builder: (popoverContext, handle) {
        return AdwPopoverSurface(
          isOsd: true,
          arrowSide: AdwPopoverArrowSide.top,
          padding: const EdgeInsets.all(8.0),
          child: SizedBox(
            width: 44.0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AdwButton.osd(
                  isFlat: true,
                  onPressed: () {
                    _volumeNotifier.value =
                        (_volumeNotifier.value + 0.1).clamp(0.0, 1.0);
                  },
                  child: const AdwIcon(AdwIcons.list_add_symbolic, size: 16.0),
                ),
                const SizedBox(height: 6.0),
                SizedBox(
                  width: 30.0,
                  height: 100.0,
                  child: ValueListenableBuilder<double>(
                    valueListenable: _volumeNotifier,
                    builder: (_, vol, __) => AdwSlider(
                      orientation: Axis.vertical,
                      isOsd: true,
                      value: vol,
                      onChanged: (v) => _volumeNotifier.value = v,
                    ),
                  ),
                ),
                const SizedBox(height: 6.0),
                AdwButton.osd(
                  isFlat: true,
                  onPressed: () {
                    _volumeNotifier.value =
                        (_volumeNotifier.value - 0.1).clamp(0.0, 1.0);
                  },
                  child:
                      const AdwIcon(AdwIcons.list_remove_symbolic, size: 16.0),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (mounted && handle.isOpen) {
      _activePopoverHandle = handle;
    } else {
      handle.dismiss();
    }
  }

  void _showDemoPopoverMenu(GlobalKey buttonKey) {
    final RenderBox? buttonBox =
        buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (buttonBox == null || !buttonBox.hasSize) return;

    _activePopoverHandle?.dismiss();
    _activePopoverHandle = null;

    final l10n = AppLocalizations.of(context)!;
    final Rect anchorRect =
        buttonBox.localToGlobal(Offset.zero) & buttonBox.size;

    late final AdwPopoverHandle handle;
    handle = showAdwPopover(
      context: context,
      anchorRect: anchorRect,
      owner: buttonKey,
      parentAnchor: AdwPopoverAnchor.bottom,
      childAnchor: AdwPopoverAnchor.top,
      offset: const Offset(0, 4),
      constraints: const BoxConstraints(
        minWidth: 160,
        maxWidth: 220,
        maxHeight: 240,
      ),
      onDismiss: () {
        if (mounted && identical(_activePopoverHandle, handle)) {
          _activePopoverHandle = null;
        }
      },
      builder: (popoverContext, handle) {
        return AdwPopoverSurface(
          arrowSide: AdwPopoverArrowSide.top,
          child: SizedBox(
            width: 160,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 1; i <= 3; i++)
                  AdwPopoverMenuItem(
                    label: l10n.buttonsItemLabel(i),
                    onTap: handle.dismiss,
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (mounted && handle.isOpen) {
      _activePopoverHandle = handle;
    } else {
      handle.dismiss();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return AdwDialog(
      title: l10n.pageStyleClasses,
      contentWidth: 800.0,
      contentHeight: 920.0,
      child: AdwToolbarView(
        bottomSafeArea: false,
        topBar: AdwHeaderBar(
          title: Text(l10n.pageStyleClasses),
          isFlat: true,
        ),
        content: Stack(
          children: [
            AdwBreakpointBin(
              breakpoints: const [
                AdwBreakpoint(name: 'narrow', maxWidth: 550.0),
              ],
              builder: (context, breakpoint, _) {
                final isNarrow = breakpoint?.name == 'narrow';

                return AdwPreferencesPage(
                  description: Text(l10n.styleClassesHint),
                  children: [
                    _buildButtonsGroup(theme, l10n, isNarrow),
                    _buildEntriesGroup(l10n, isNarrow),
                    _buildToggleGroupsGroup(l10n, isNarrow),
                    _buildLinkedControlsGroup(l10n),
                    _buildLabelsGroup(theme, l10n, isNarrow),
                    _buildCardsAndListsGroup(theme, l10n),
                    _buildAppIconsGroup(theme, l10n),
                    _buildCheckButtonsGroup(theme, l10n),
                    _buildToolbarsGroup(theme, l10n),
                    _buildBackgroundsGroup(theme, l10n),
                    _buildMiscGroup(context, theme, l10n),
                  ],
                );
              },
            ),
            if (_osdProgress)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AdwTooltip(
                  message: 'osd',
                  child: AdwProgressBar(
                    value: 0.5,
                    isOsd: true,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildButtonsGroup(
    AdwThemeData theme,
    AppLocalizations l10n,
    bool isNarrow,
  ) {
    final row1Left = Row(
      children: [
        Expanded(
          child: AdwButton(
            onPressed: () {},
            child: Text(
              l10n.styleClassesRegular,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: 6.0),
        Expanded(
          child: AdwTooltip(
            message: 'flat',
            child: AdwButton.flat(
              onPressed: () {},
              child: Text(
                l10n.styleClassesFlat,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ],
    );

    final row1Right = Row(
      children: [
        Expanded(
          child: AdwTooltip(
            message: 'suggested-action',
            child: AdwButton.suggested(
              onPressed: () {},
              child: Text(
                l10n.styleClassesSuggested,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6.0),
        Expanded(
          child: AdwTooltip(
            message: 'destructive-action',
            child: AdwButton.destructive(
              onPressed: () {},
              child: Text(
                l10n.styleClassesDestructive,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ],
    );

    return AdwPreferencesGroup(
      boxed: false,
      title: Text(l10n.pageButtons),
      description: Text(l10n.styleClassesButtonsDesc),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isNarrow) ...[
              row1Left,
              const SizedBox(height: 6.0),
              row1Right,
            ] else
              Row(
                children: [
                  Expanded(child: row1Left),
                  const SizedBox(width: 6.0),
                  Expanded(child: row1Right),
                ],
              ),
            const SizedBox(height: 12.0),
            Row(
              children: [
                Expanded(
                  child: Center(
                    child: AdwTooltip(
                      message: 'circular',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AdwButton(
                            isCircular: true,
                            width: 34.0,
                            height: 34.0,
                            onPressed: () {},
                            child: const AdwIcon(
                              AdwIcons.list_add_symbolic,
                              size: 16.0,
                            ),
                          ),
                          const SizedBox(width: 6.0),
                          AdwButton(
                            isCircular: true,
                            width: 34.0,
                            height: 34.0,
                            onPressed: () {},
                            child: const Text('A'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6.0),
                Expanded(
                  child: Center(
                    child: AdwTooltip(
                      message: 'pill',
                      child: AdwButton.pill(
                        onPressed: () {},
                        child: Text(
                          l10n.styleClassesPillButton,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6.0),
                Expanded(
                  child: Center(
                    child: AdwTooltip(
                      message: 'osd',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AdwButton.osd(
                            onPressed: () {},
                            child: const AdwIcon(
                              AdwIcons.go_previous_symbolic,
                              size: 16.0,
                            ),
                          ),
                          const SizedBox(width: 6.0),
                          AdwButton.osd(
                            onPressed: () {},
                            child: const AdwIcon(
                              AdwIcons.go_next_symbolic,
                              size: 16.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEntriesGroup(AppLocalizations l10n, bool isNarrow) {
    final regularEntry = AdwEntry(
      controller: _entryRegular,
      placeholder: l10n.styleClassesRegular,
      suffix: const AdwIcon(AdwIcons.edit_copy_symbolic),
    );
    final successEntry = AdwTooltip(
      message: 'success',
      child: AdwEntry(
        controller: _entrySuccess,
        placeholder: l10n.styleClassesSuccess,
        style: AdwEntryStyle.success,
        suffix: const AdwIcon(AdwIcons.edit_copy_symbolic),
      ),
    );
    final warningEntry = AdwTooltip(
      message: 'warning',
      child: AdwEntry(
        controller: _entryWarning,
        placeholder: l10n.styleClassesWarning,
        style: AdwEntryStyle.warning,
        suffix: const AdwIcon(AdwIcons.edit_copy_symbolic),
      ),
    );
    final errorEntry = AdwTooltip(
      message: 'error',
      child: AdwEntry(
        controller: _entryError,
        placeholder: l10n.styleClassesError,
        style: AdwEntryStyle.error,
        suffix: const AdwIcon(AdwIcons.edit_copy_symbolic),
      ),
    );

    return AdwPreferencesGroup(
      boxed: false,
      title: Text(l10n.styleClassesEntries),
      children: [
        Column(
          children: [
            if (isNarrow) ...[
              regularEntry,
              const SizedBox(height: 6.0),
              successEntry,
              const SizedBox(height: 6.0),
              warningEntry,
              const SizedBox(height: 6.0),
              errorEntry,
            ] else ...[
              Row(
                children: [
                  Expanded(child: regularEntry),
                  const SizedBox(width: 6.0),
                  Expanded(child: successEntry),
                ],
              ),
              const SizedBox(height: 6.0),
              Row(
                children: [
                  Expanded(child: warningEntry),
                  const SizedBox(width: 6.0),
                  Expanded(child: errorEntry),
                ],
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildToggleGroupsGroup(AppLocalizations l10n, bool isNarrow) {
    final flatGroup = AdwTooltip(
      message: 'flat',
      child: AdwToggleGroup<int>(
        style: AdwToggleGroupStyle.flat,
        homogeneous: true,
        selectedValue: _flatToggle,
        onChanged: (v) => setState(() => _flatToggle = v),
        items: [
          AdwToggleItem.withLabel(
            value: 0,
            label: Text(l10n.styleClassesFlat),
          ),
          AdwToggleItem.withLabel(
            value: 1,
            label: Text(l10n.styleClassesFlat),
          ),
        ],
      ),
    );

    final roundGroup = AdwTooltip(
      message: 'round',
      child: AdwToggleGroup<int>(
        style: AdwToggleGroupStyle.round,
        homogeneous: true,
        selectedValue: _roundToggle,
        onChanged: (v) => setState(() => _roundToggle = v),
        items: [
          AdwToggleItem.withLabel(
            value: 0,
            label: Text(l10n.styleClassesRound),
          ),
          AdwToggleItem.withLabel(
            value: 1,
            label: Text(l10n.styleClassesRound),
          ),
        ],
      ),
    );

    final osdGroup = AdwTooltip(
      message: 'osd',
      child: AdwToggleGroup<int>(
        style: AdwToggleGroupStyle.osd,
        homogeneous: true,
        selectedValue: _osdToggle,
        items: [
          AdwToggleItem(value: 0, label: Text(l10n.styleClassesOsd)),
          AdwToggleItem(value: 1, label: Text(l10n.styleClassesOsd)),
        ],
        onChanged: (value) => setState(() => _osdToggle = value),
      ),
    );

    return AdwPreferencesGroup(
      boxed: false,
      title: Text(l10n.pageToggleGroups),
      description: Text(l10n.styleClassesToggleGroupsDesc),
      children: [
        if (isNarrow)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              flatGroup,
              const SizedBox(height: 6.0),
              roundGroup,
              const SizedBox(height: 6.0),
              osdGroup,
            ],
          )
        else
          Row(
            children: [
              Expanded(child: flatGroup),
              const SizedBox(width: 6.0),
              Expanded(child: roundGroup),
              const SizedBox(width: 6.0),
              Expanded(child: osdGroup),
            ],
          ),
      ],
    );
  }

  Widget _buildLinkedControlsGroup(AppLocalizations l10n) {
    return AdwPreferencesGroup(
      boxed: false,
      title: Text(l10n.styleClassesLinkedControls),
      description: Text(l10n.styleClassesLinkedControlsDesc),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AdwTooltip(
                  message: 'linked',
                  child: AdwLinkedBox(
                    children: [
                      AdwButton(
                        width: 34.0,
                        height: 34.0,
                        padding: EdgeInsets.zero,
                        isChecked: _linkedViewToggle == 0,
                        borderRadius: BorderRadius.zero,
                        onPressed: () => setState(() => _linkedViewToggle = 0),
                        child: const AdwViewGridIcon(size: 16.0),
                      ),
                      AdwButton(
                        width: 34.0,
                        height: 34.0,
                        padding: EdgeInsets.zero,
                        isChecked: _linkedViewToggle == 1,
                        borderRadius: BorderRadius.zero,
                        onPressed: () => setState(() => _linkedViewToggle = 1),
                        child: const AdwIcon(
                          AdwIcons.view_list_symbolic,
                          size: 16.0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6.0),
                Expanded(
                  child: AdwTooltip(
                    message: 'linked',
                    child: AdwLinkedBox(
                      mainAxisSize: MainAxisSize.max,
                      children: [
                        Expanded(
                          child: AdwEntry(
                            controller: _linkedEntry1,
                            placeholder: l10n.styleClassesEntry,
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        Expanded(
                          child: AdwEntry(
                            controller: _linkedEntry2,
                            placeholder: l10n.styleClassesEntry,
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        AdwButton(
                          height: 34.0,
                          padding: const EdgeInsets.symmetric(horizontal: 17.0),
                          borderRadius: BorderRadius.zero,
                          onPressed: () {},
                          child: Text(l10n.styleClassesButton),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6.0),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AdwTooltip(
                  message: 'linked',
                  child: AdwLinkedBox(
                    direction: Axis.vertical,
                    children: [
                      AdwButton(
                        width: 34.0,
                        height: 34.0,
                        padding: EdgeInsets.zero,
                        borderRadius: BorderRadius.zero,
                        onPressed: () {},
                        child: const AdwIcon(
                          AdwIcons.edit_cut_symbolic,
                          size: 16.0,
                        ),
                      ),
                      AdwButton(
                        width: 34.0,
                        height: 34.0,
                        padding: EdgeInsets.zero,
                        borderRadius: BorderRadius.zero,
                        onPressed: () {},
                        child: const AdwIcon(
                          AdwIcons.edit_copy_symbolic,
                          size: 16.0,
                        ),
                      ),
                      AdwButton(
                        width: 34.0,
                        height: 34.0,
                        padding: EdgeInsets.zero,
                        borderRadius: BorderRadius.zero,
                        onPressed: () {},
                        child: const AdwIcon(
                          AdwIcons.edit_paste_symbolic,
                          size: 16.0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6.0),
                Expanded(
                  child: AdwTooltip(
                    message: 'linked',
                    child: AdwLinkedBox(
                      direction: Axis.vertical,
                      children: [
                        AdwEntry(
                          controller: _streetEntry,
                          placeholder: l10n.styleClassesStreet,
                          borderRadius: BorderRadius.zero,
                        ),
                        AdwEntry(
                          controller: _cityEntry,
                          placeholder: l10n.styleClassesCity,
                          borderRadius: BorderRadius.zero,
                        ),
                        AdwEntry(
                          controller: _provinceEntry,
                          placeholder: l10n.styleClassesProvince,
                          borderRadius: BorderRadius.zero,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLabelsGroup(
    AdwThemeData theme,
    AppLocalizations l10n,
    bool isNarrow,
  ) {
    final typo = theme.typography;
    final colors = theme.colors;

    final leftColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdwTooltip(
          message: 'title-1',
          child: Text(l10n.styleClassesTitle1, style: typo.title1),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'title-2',
          child: Text(l10n.styleClassesTitle2, style: typo.title2),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'title-3',
          child: Text(l10n.styleClassesTitle3, style: typo.title3),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'title-4',
          child: Text(l10n.styleClassesTitle4, style: typo.title4),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'monospace',
          child: Text(l10n.styleClassesMonospace, style: typo.code),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'numeric',
          child: Text(
            l10n.styleClassesNumeric,
            style: typo.body.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'accent',
          child: Text(
            l10n.styleClassesAccent,
            style: typo.body.copyWith(color: colors.standaloneAccentColor),
          ),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'success',
          child: Text(
            l10n.styleClassesSuccess,
            style: typo.body.copyWith(color: colors.standaloneSuccessColor),
          ),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'warning',
          child: Text(
            l10n.styleClassesWarning,
            style: typo.body.copyWith(color: colors.standaloneWarningColor),
          ),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'error',
          child: Text(
            l10n.styleClassesError,
            style: typo.body.copyWith(color: colors.standaloneErrorColor),
          ),
        ),
      ],
    );

    final rightColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdwTooltip(
          message: 'document',
          child: Text(
            l10n.styleClassesDocumentText,
            style: typo.body.copyWith(height: 1.45),
          ),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'heading',
          child: Text(l10n.styleClassesHeading, style: typo.heading),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'body',
          child: Text(l10n.styleClassesBodyText, style: typo.body),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'caption-heading',
          child: Text(
            l10n.styleClassesCaptionHeading,
            style: typo.captionHeading,
          ),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'caption',
          child: Text(l10n.styleClassesCaptionText, style: typo.caption),
        ),
        const SizedBox(height: 12.0),
        AdwTooltip(
          message: 'dimmed',
          child: Text(
            l10n.styleClassesDimmedText,
            style: typo.body.copyWith(color: colors.secondaryForeground),
          ),
        ),
      ],
    );

    return AdwPreferencesGroup(
      boxed: false,
      title: Text(l10n.styleClassesLabels),
      children: [
        if (isNarrow)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              leftColumn,
              const SizedBox(height: 12.0),
              rightColumn,
            ],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: leftColumn),
              const SizedBox(width: 18.0),
              Expanded(child: rightColumn),
            ],
          ),
      ],
    );
  }

  Widget _buildCardsAndListsGroup(AdwThemeData theme, AppLocalizations l10n) {
    return AdwPreferencesGroup(
      boxed: false,
      title: Text(l10n.styleClassesCardsAndLists),
      description: Text(l10n.styleClassesCardsAndListsDesc),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 100.0,
              child: Row(
                children: [
                  Expanded(
                    child: AdwTooltip(
                      message: 'card',
                      child: AdwCard(
                        alignment: Alignment.center,
                        child: Text(
                          l10n.styleClassesCard,
                          textAlign: TextAlign.center,
                          style: theme.typography.body,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12.0),
                  Expanded(
                    child: AdwTooltip(
                      message: 'card, activatable',
                      child: AdwCard(
                        activatable: true,
                        onPressed: () {},
                        alignment: Alignment.center,
                        child: Text(
                          l10n.styleClassesCardActivatable,
                          textAlign: TextAlign.center,
                          style: theme.typography.body,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12.0),
                  Expanded(
                    child: AdwTooltip(
                      message: 'card',
                      child: AdwCard(
                        activatable: true,
                        onPressed: () {},
                        alignment: Alignment.center,
                        child: Text(
                          l10n.styleClassesCardButton,
                          textAlign: TextAlign.center,
                          style: theme.typography.body,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12.0),
            AdwTooltip(
              message: 'boxed-list',
              child: AdwPreferencesGroup(
                boxed: true,
                children: [
                  AdwActionRow(
                    title: Text(l10n.styleClassesRow),
                    isActivatable: false,
                  ),
                  AdwActionRow(
                    title: Text(l10n.styleClassesRowActivatable),
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAppIconsGroup(AdwThemeData theme, AppLocalizations l10n) {
    return AdwPreferencesGroup(
      boxed: false,
      title: Text(l10n.styleClassesAppIcons),
      description: Text(l10n.styleClassesAppIconsDesc),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AdwTooltip(
                  message: 'icon-dropshadow',
                  child: AdwaitterAppLogo(size: 128.0),
                ),
                const SizedBox(height: 6.0),
                Text('128', style: theme.typography.body),
              ],
            ),
            const SizedBox(width: 12.0),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AdwTooltip(
                  message: 'icon-dropshadow',
                  child: AdwaitterAppLogo(size: 64.0),
                ),
                const SizedBox(height: 6.0),
                Text('64', style: theme.typography.body),
              ],
            ),
            const SizedBox(width: 12.0),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AdwTooltip(
                  message: 'lowres-icon',
                  child: AdwaitterAppLogo(size: 32.0),
                ),
                const SizedBox(height: 6.0),
                Text('32', style: theme.typography.body),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCheckButtonsGroup(AdwThemeData theme, AppLocalizations l10n) {
    return AdwPreferencesGroup(
      boxed: false,
      title: Text(l10n.styleClassesCheckButtons),
      description: Text(l10n.styleClassesCheckButtonsDesc),
      children: [
        Row(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 28.0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        AdwCheckbox(
                          value: _regCheck1,
                          size: 20.0,
                          onChanged: (v) => setState(() => _regCheck1 = v),
                        ),
                        const SizedBox(width: 12.0),
                        AdwCheckbox(
                          value: _regCheck2,
                          size: 20.0,
                          onChanged: (v) => setState(() => _regCheck2 = v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6.0),
                  Text(l10n.styleClassesRegular, style: theme.typography.body),
                ],
              ),
            ),
            const SizedBox(width: 12.0),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 28.0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        AdwTooltip(
                          message: 'selection-mode',
                          child: AdwCheckbox(
                            selectionMode: true,
                            value: _selCheck1,
                            onChanged: (v) => setState(() => _selCheck1 = v),
                          ),
                        ),
                        const SizedBox(width: 12.0),
                        AdwTooltip(
                          message: 'selection-mode',
                          child: AdwCheckbox(
                            selectionMode: true,
                            value: _selCheck2,
                            onChanged: (v) => setState(() => _selCheck2 = v),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6.0),
                  Text(
                    l10n.styleClassesSelectionMode,
                    style: theme.typography.body,
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildToolbarsGroup(AdwThemeData theme, AppLocalizations l10n) {
    return AdwPreferencesGroup(
      boxed: false,
      title: Text(l10n.styleClassesToolbars),
      description: Text(l10n.styleClassesToolbarsDesc),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdwTooltip(
              message: 'toolbar',
              child: Container(
                padding: const EdgeInsets.all(6.0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15.0),
                  border: Border.all(color: theme.colors.borderColor),
                ),
                child: Row(
                  children: [
                    AdwTooltip(
                      message: 'raised',
                      child: AdwButton(
                        key: _openMenuBtnKey,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10.0,
                          vertical: 5.0,
                        ),
                        onPressed: () => _showDemoPopoverMenu(_openMenuBtnKey),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(l10n.buttonsOpenLabel),
                            const SizedBox(width: 4.0),
                            const AdwIcon(
                              AdwIcons.pan_down_symbolic,
                              size: 16.0,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6.0),
                    AdwButton.flat(
                      width: 34.0,
                      height: 34.0,
                      padding: EdgeInsets.zero,
                      onPressed: () {},
                      child: const AdwTabNewIcon(size: 16.0),
                    ),
                    const Spacer(),
                    AdwButton.flat(
                      width: 34.0,
                      height: 34.0,
                      padding: EdgeInsets.zero,
                      onPressed: () {},
                      child: const AdwIcon(
                        AdwIcons.edit_undo_symbolic,
                        size: 16.0,
                      ),
                    ),
                    const SizedBox(width: 6.0),
                    AdwButton.flat(
                      width: 34.0,
                      height: 34.0,
                      padding: EdgeInsets.zero,
                      onPressed: () {},
                      child: const AdwIcon(
                        AdwIcons.edit_redo_symbolic,
                        size: 16.0,
                      ),
                    ),
                    const SizedBox(width: 18.0),
                    AdwButton.flat(
                      key: _moreMenuBtnKey,
                      width: 34.0,
                      height: 34.0,
                      padding: EdgeInsets.zero,
                      onPressed: () => _showDemoPopoverMenu(_moreMenuBtnKey),
                      child: const AdwIcon(
                        AdwIcons.view_more_symbolic,
                        size: 16.0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12.0),
            AdwTooltip(
              message: 'toolbar, osd',
              child: AdwOsdSurface(
                padding: const EdgeInsets.all(12.0),
                child: Row(
                  children: [
                    AdwButton.osd(
                      isFlat: true,
                      onPressed: () {},
                      child: const AdwIcon(
                        AdwIcons.media_skip_backward_symbolic,
                        size: 16.0,
                      ),
                    ),
                    const SizedBox(width: 6.0),
                    AdwButton.osd(
                      isFlat: true,
                      onPressed: () => setState(() => _isPlaying = !_isPlaying),
                      child: AdwIcon(
                        _isPlaying
                            ? AdwIcons.media_playback_pause_symbolic
                            : AdwIcons.media_playback_start_symbolic,
                        size: 16.0,
                      ),
                    ),
                    const SizedBox(width: 6.0),
                    AdwButton.osd(
                      isFlat: true,
                      onPressed: () {},
                      child: const AdwIcon(
                        AdwIcons.media_skip_forward_symbolic,
                        size: 16.0,
                      ),
                    ),
                    const SizedBox(width: 12.0),
                    Expanded(
                      child: AdwSlider(
                        isOsd: true,
                        value: _mediaProgress,
                        onChanged: (v) => setState(() => _mediaProgress = v),
                      ),
                    ),
                    const SizedBox(width: 12.0),
                    ValueListenableBuilder<double>(
                      valueListenable: _volumeNotifier,
                      builder: (_, vol, __) => AdwButton.osd(
                        key: _volumeBtnKey,
                        isFlat: true,
                        onPressed: _showVolumePopover,
                        child: AdwIcon(_volumeIcon(vol), size: 16.0),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBackgroundsGroup(AdwThemeData theme, AppLocalizations l10n) {
    return AdwPreferencesGroup(
      boxed: false,
      title: Text(l10n.styleClassesBackgrounds),
      description: Text(l10n.styleClassesBackgroundsDesc),
      children: [
        SizedBox(
          height: 100.0,
          child: Row(
            children: [
              Expanded(
                child: AdwTooltip(
                  message: 'background',
                  child: Container(
                    color: theme.colors.windowBackground,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(8.0),
                    child: Text(
                      l10n.styleClassesBackground,
                      textAlign: TextAlign.center,
                      style: theme.typography.body.copyWith(
                        color: theme.colors.windowForeground,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: AdwTooltip(
                  message: 'view',
                  child: Container(
                    color: theme.colors.viewBackground,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(8.0),
                    child: Text(
                      l10n.styleClassesView,
                      textAlign: TextAlign.center,
                      style: theme.typography.body.copyWith(
                        color: theme.colors.viewForeground,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: AdwTooltip(
                  message: 'osd',
                  child: Container(
                    color: theme.colors.osdBackground,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(8.0),
                    child: Text(
                      l10n.styleClassesOsd,
                      textAlign: TextAlign.center,
                      style: theme.typography.body.copyWith(
                        color: theme.colors.osdForeground,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMiscGroup(
    BuildContext context,
    AdwThemeData theme,
    AppLocalizations l10n,
  ) {
    return AdwPreferencesGroup(
      boxed: true,
      title: Text(l10n.styleClassesMisc),
      children: [
        AdwActionRow(
          title: Text(l10n.styleClassesStatusPages),
          onPressed: () => _openStatusPagesDialog(context),
          trailing: AdwIcon(
            AdwIcons.go_next_symbolic,
            size: 16.0,
            color: theme.colors.secondaryForeground,
          ),
        ),
        AdwActionRow(
          title: Text(l10n.splitViewSidebar),
          onPressed: () => _openSidebarDialog(context),
          trailing: AdwIcon(
            AdwIcons.go_next_symbolic,
            size: 16.0,
            color: theme.colors.secondaryForeground,
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: AdwWindow.develMode,
          builder: (context, isDevel, _) => AdwSwitchRow(
            title: Text(l10n.styleClassesDevWindow),
            subtitle: Text(l10n.styleClassesDevWindowDesc),
            value: isDevel,
            onChanged: (v) => AdwWindow.develMode.value = v,
          ),
        ),
        AdwSwitchRow(
          title: Text(l10n.styleClassesOsdProgress),
          subtitle: Text(l10n.styleClassesOsdProgressDesc),
          value: _osdProgress,
          onChanged: (v) => setState(() => _osdProgress = v),
        ),
      ],
    );
  }
}
