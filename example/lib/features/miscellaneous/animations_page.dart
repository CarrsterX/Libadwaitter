import 'dart:math' as math;

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

enum _AnimMode { timed, spring }

enum _AnimState { idle, playing, paused, finished }

class AnimationsPage extends StatefulWidget {
  const AnimationsPage({super.key});

  @override
  State<AnimationsPage> createState() => _AnimationsPageState();
}

class _AnimationsPageState extends State<AnimationsPage>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration? _lastTick;
  double _elapsedMs = 0.0;

  _AnimMode _mode = _AnimMode.timed;
  _AnimState _state = _AnimState.idle;

  // Timed animation parameters (`adw-demo-page-animations.ui` & `.c`)
  AdwEasing _easing = AdwEasing.easeInOutCubic;
  double _durationMs = 500.0;
  double _repeatCount = 1.0;
  bool _reverse = false;
  bool _alternate = false;

  // Spring animation parameters (`adw-demo-page-animations.ui` & `.c`)
  double _initialVelocity = 0.0;
  double _damping = 10.0;
  double _mass = 1.0;
  double _stiffness = 100.0;
  double _epsilon = 0.001;
  bool _springClamp = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    if (_state != _AnimState.playing) return;
    final dtMs = _lastTick == null
        ? 0.0
        : (elapsed - _lastTick!).inMicroseconds / 1000.0;
    _lastTick = elapsed;

    final nextElapsed = _elapsedMs + dtMs;
    final estDuration = _estimatedDurationMs();

    if (estDuration.isFinite && nextElapsed >= estDuration) {
      _ticker.stop();
      _lastTick = null;
      setState(() {
        _elapsedMs = estDuration;
        _state = _AnimState.finished;
      });
    } else {
      setState(() {
        _elapsedMs = nextElapsed;
      });
    }
  }

  double _estimatedDurationMs() {
    if (_mode == _AnimMode.timed) {
      final count = _repeatCount.round();
      if (count <= 0) return double.infinity;
      return _durationMs * count;
    }
    return _calculateSpringDurationMs();
  }

  double _currentProgress() {
    if (_state == _AnimState.idle) {
      return 0.0;
    }
    if (_state == _AnimState.finished) {
      if (_mode == _AnimMode.timed) {
        final count = _repeatCount.round();
        final rev =
            _alternate ? (count % 2 == 1 ? !_reverse : _reverse) : _reverse;
        return _alternate == rev ? 1.0 : 0.0;
      }
      return 1.0;
    }
    if (_mode == _AnimMode.timed) {
      return _calculateTimedValue(_elapsedMs);
    }
    return _calculateSpringValue(_elapsedMs);
  }

  double _calculateTimedValue(double tMs) {
    if (_durationMs <= 0) return 1.0;
    final totalIter = tMs / _durationMs;
    final iteration = totalIter.floor();
    var progress = totalIter - iteration;

    var rev = false;
    if (_alternate) {
      rev = (iteration % 2) != 0;
    }
    if (_reverse) {
      rev = !rev;
    }

    final est = _estimatedDurationMs();
    if (est.isFinite && tMs >= est) {
      return _alternate == rev ? 1.0 : 0.0;
    }

    if (rev) {
      progress = 1.0 - progress;
    }

    return _easing.transform(progress);
  }

  double _calculateSpringDurationMs() {
    final m = _mass <= 0.0 ? 0.001 : _mass;
    final s = _stiffness <= 0.0 ? 0.001 : _stiffness;
    final dampingRatio = _damping / (2.0 * math.sqrt(m * s));
    return AdwSpringParams(
      dampingRatio: dampingRatio,
      mass: m,
      stiffness: s,
    ).estimateDurationMs(
      initialVelocity: _initialVelocity,
      epsilon: _epsilon,
      clamp: _springClamp,
    );
  }

  double _calculateSpringValue(double tMs) {
    final m = _mass <= 0.0 ? 0.001 : _mass;
    final s = _stiffness <= 0.0 ? 0.001 : _stiffness;
    final dampingRatio = _damping / (2.0 * math.sqrt(m * s));
    return AdwSpringParams(
      dampingRatio: dampingRatio,
      mass: m,
      stiffness: s,
    ).evaluate(
      tMs,
      initialVelocity: _initialVelocity,
      epsilon: _epsilon,
      clamp: _springClamp,
    );
  }

  void _resetAnimation() {
    _ticker.stop();
    _lastTick = null;
    setState(() {
      _elapsedMs = 0.0;
      _state = _AnimState.idle;
    });
  }

  void _playPauseAnimation() {
    if (_state == _AnimState.playing) {
      _ticker.stop();
      _lastTick = null;
      setState(() {
        _state = _AnimState.paused;
      });
    } else if (_state == _AnimState.paused) {
      _lastTick = null;
      setState(() {
        _state = _AnimState.playing;
      });
      _ticker.start();
    } else {
      _lastTick = null;
      setState(() {
        _elapsedMs = 0.0;
        _state = _AnimState.playing;
      });
      _ticker.start();
    }
  }

  void _skipAnimation() {
    _ticker.stop();
    _lastTick = null;
    setState(() {
      final est = _estimatedDurationMs();
      _elapsedMs = est.isFinite ? est : _durationMs;
      _state = _AnimState.finished;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final progress = _currentProgress();
    final isPlaying = _state == _AnimState.playing;
    final canReset = _state != _AnimState.idle;
    final canSkip = _state != _AnimState.finished;
    final bottomInset = adwBottomSystemInset(context);
    final transitionDuration = AdwCurves.resolve(
      context,
      AdwCurves.normalDuration,
    );

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(12.0, 36.0, 12.0, 36.0 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Animated green ball inside 400px AdwClamp (`timed_animation_sample`)
            AdwClamp(
              maximumSize: 400.0,
              tighteningThreshold: 300.0,
              minimumMargin: 0.0,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 36.0),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final trackWidth = constraints.maxWidth;
                    const ballSize = 30.0;
                    final offset = (trackWidth - ballSize) * (progress - 0.5);

                    return SizedBox(
                      width: trackWidth,
                      height: ballSize,
                      child: Center(
                        child: Transform.translate(
                          offset: Offset(offset, 0.0),
                          child: Container(
                            width: ballSize,
                            height: ballSize,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  AdwColors.green2,
                                  AdwColors.green5,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // Title & Description (`.timed-animation-page > box > label.title`)
            Text(
              l10n.pageAnimations,
              style: theme.typography.title1,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12.0),
            Text(
              l10n.animationsSubtitle,
              style: theme.typography.body,
              textAlign: TextAlign.center,
            ),

            // Playback controls (`timed_animation_button_box`, forced LTR)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30.0),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AdwButton(
                      style: AdwButtonStyle.flat,
                      isCircular: true,
                      width: 34.0,
                      height: 34.0,
                      onPressed: canReset ? _resetAnimation : null,
                      child: const AdwIcon(
                        AdwIcons.media_skip_backward_symbolic,
                        size: 16.0,
                      ),
                    ),
                    const SizedBox(width: 18.0),
                    AdwButton(
                      style: AdwButtonStyle.suggested,
                      isCircular: true,
                      width: 48.0,
                      height: 48.0,
                      onPressed: _playPauseAnimation,
                      child: AdwIcon(
                        isPlaying
                            ? AdwIcons.media_playback_pause_symbolic
                            : AdwIcons.media_playback_start_symbolic,
                        size: 16.0,
                      ),
                    ),
                    const SizedBox(width: 18.0),
                    AdwButton(
                      style: AdwButtonStyle.flat,
                      isCircular: true,
                      width: 34.0,
                      height: 34.0,
                      onPressed: canSkip ? _skipAnimation : null,
                      child: const AdwIcon(
                        AdwIcons.media_skip_forward_symbolic,
                        size: 16.0,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // `AdwInlineViewSwitcher` (`width-request: 250`, `margin-bottom: 32`)
            Padding(
              padding: const EdgeInsets.only(bottom: 32.0),
              child: SizedBox(
                width: 250.0,
                child: AdwToggleGroup<_AnimMode>(
                  homogeneous: true,
                  selectedValue: _mode,
                  onChanged: (nextMode) {
                    if (_mode == nextMode) return;
                    _mode = nextMode;
                    _resetAnimation();
                  },
                  items: [
                    AdwToggleItem.withLabel(
                      value: _AnimMode.timed,
                      label: Text(l10n.animationsTimed),
                    ),
                    AdwToggleItem.withLabel(
                      value: _AnimMode.spring,
                      label: Text(l10n.animationsSpring),
                    ),
                  ],
                ),
              ),
            ),

            // `animation_preferences_stack` inside 400px `AdwClamp`
            AdwClamp(
              maximumSize: 400.0,
              tighteningThreshold: 300.0,
              minimumMargin: 0.0,
              child: AnimatedSize(
                duration: transitionDuration,
                curve: AdwCurves.standard,
                alignment: Alignment.topCenter,
                clipBehavior: Clip.none,
                child: AnimatedSwitcher(
                  duration: transitionDuration,
                  switchInCurve: AdwCurves.standard,
                  switchOutCurve: AdwCurves.standard,
                  layoutBuilder: (currentChild, previousChildren) {
                    return Stack(
                      alignment: Alignment.topCenter,
                      children: <Widget>[
                        for (final prev in previousChildren)
                          Positioned(
                            top: 0.0,
                            left: 0.0,
                            right: 0.0,
                            child: prev,
                          ),
                        if (currentChild != null) currentChild,
                      ],
                    );
                  },
                  child: _mode == _AnimMode.timed
                      ? _buildTimedGroup()
                      : _buildSpringGroup(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimedGroup() {
    final l10n = AppLocalizations.of(context)!;
    return AdwPreferencesGroup(
      key: const ValueKey('Timed'),
      children: [
        AdwComboRow<AdwEasing>(
          title: Text(l10n.animationsEasing),
          items: AdwEasing.values,
          selectedItem: _easing,
          itemTitleBuilder: (e) => e.label,
          onSelected: (e) => setState(() => _easing = e),
        ),
        AdwSpinRow(
          title: Text(l10n.animationsDuration),
          value: _durationMs,
          min: 100.0,
          max: 4000.0,
          step: 50.0,
          onChanged: (v) => setState(() => _durationMs = v),
        ),
        AdwSpinRow(
          title: Text(l10n.animationsRepeatCount),
          value: _repeatCount,
          min: 0.0,
          max: 10.0,
          step: 1.0,
          onChanged: (v) => setState(() => _repeatCount = v),
        ),
        AdwSwitchRow(
          title: Text(l10n.animationsReverse),
          value: _reverse,
          onChanged: (v) => setState(() => _reverse = v),
        ),
        AdwSwitchRow(
          title: Text(l10n.animationsAlternate),
          value: _alternate,
          onChanged: (v) => setState(() => _alternate = v),
        ),
      ],
    );
  }

  Widget _buildSpringGroup() {
    final l10n = AppLocalizations.of(context)!;
    return AdwPreferencesGroup(
      key: const ValueKey('Spring'),
      children: [
        AdwSpinRow(
          title: Text(l10n.animationsInitialVelocity),
          value: _initialVelocity,
          min: -1000.0,
          max: 1000.0,
          step: 1.0,
          onChanged: (v) => setState(() => _initialVelocity = v),
        ),
        AdwSpinRow(
          title: Text(l10n.animationsDamping),
          value: _damping,
          min: 0.0,
          max: 1000.0,
          step: 1.0,
          onChanged: (v) => setState(() => _damping = v),
        ),
        AdwSpinRow(
          title: Text(l10n.animationsMass),
          value: _mass,
          min: 0.01,
          max: 100.0,
          step: 1.0,
          decimalDigits: 2,
          onChanged: (v) => setState(() => _mass = v),
        ),
        AdwSpinRow(
          title: Text(l10n.animationsStiffness),
          value: _stiffness,
          min: 1.0,
          max: 1000.0,
          step: 1.0,
          onChanged: (v) => setState(() => _stiffness = v),
        ),
        AdwSpinRow(
          title: Text(l10n.animationsEpsilon),
          value: _epsilon,
          min: 0.0001,
          max: 0.01,
          step: 0.001,
          decimalDigits: 5,
          onChanged: (v) => setState(() => _epsilon = v),
        ),
        AdwSwitchRow(
          title: Text(l10n.animationsClamp),
          value: _springClamp,
          onChanged: (v) => setState(() => _springClamp = v),
        ),
      ],
    );
  }
}
