import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'glass_surface.dart';

/// Tactile press-down scale feedback with optional light haptic feedback.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.enableHaptic = true,
    this.pressedScale = 0.96,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool enableHaptic;
  final double pressedScale;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
      onTapUp: widget.onTap == null ? null : (_) => _setPressed(false),
      onTapCancel: widget.onTap == null ? null : () => _setPressed(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.enableHaptic) {
                HapticFeedback.lightImpact();
              }
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Smooth staggered entrance animation (fade + gentle upward slide).
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 360),
    this.offsetY = 14,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    return _DelayedReveal(
      delay: delay,
      duration: duration,
      offsetY: offsetY,
      child: child,
    );
  }
}

class _DelayedReveal extends StatefulWidget {
  const _DelayedReveal({
    required this.delay,
    required this.duration,
    required this.offsetY,
    required this.child,
  });

  final Duration delay;
  final Duration duration;
  final double offsetY;
  final Widget child;

  @override
  State<_DelayedReveal> createState() => _DelayedRevealState();
}

class _DelayedRevealState extends State<_DelayedReveal> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _visible = true);
      });
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) setState(() => _visible = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // No AnimatedOpacity here: an opacity layer wraps its children in a
    // saveLayer, so a BackdropFilter inside it only blurs the layer's own
    // (empty) content and pops in when the fade ends. Slide only.
    return AnimatedSlide(
      offset: _visible ? Offset.zero : Offset(0, widget.offsetY / 100.0),
      duration: widget.duration,
      curve: Curves.easeOutCubic,
      child: widget.child,
    );
  }
}

/// Liquid Glass segmented capsule with a fluid sliding specular droplet pill,
/// matching the bottom navbar design language across light and dark modes.
class GlassSegmentedControl<T> extends StatelessWidget {
  const GlassSegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    this.labelBuilder,
    this.itemBuilder,
    required this.onChanged,
    this.height = 46,
    this.borderRadius = 24,
    this.padding = const EdgeInsets.all(4),
    this.fontSize,
    this.enableBlur = true,
  }) : assert(labelBuilder != null || itemBuilder != null);

  final List<T> options;
  final T selected;
  final String Function(T option)? labelBuilder;
  final Widget Function(T option, bool isSelected, Color color)? itemBuilder;
  final ValueChanged<T> onChanged;
  final double height;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double? fontSize;
  final bool enableBlur;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedIndex = options
        .indexOf(selected)
        .clamp(0, options.length - 1);
    final count = options.length;
    final alignX = count <= 1
        ? 0.0
        : -1.0 + (2.0 * selectedIndex / (count - 1));

    return GlassSurface(
      borderRadius: borderRadius,
      padding: padding,
      enableBlur: enableBlur,
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            AnimatedAlign(
              alignment: Alignment(alignX, 0),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              child: FractionallySizedBox(
                widthFactor: 1 / count,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(borderRadius - 4),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? [
                              Colors.white.withValues(alpha: 0.28),
                              Colors.white.withValues(alpha: 0.14),
                            ]
                          : [
                              AppColors.ctaStart.withValues(alpha: 0.92),
                              AppColors.peach.withValues(alpha: 0.86),
                            ],
                    ),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.34)
                          : Colors.white.withValues(alpha: 0.88),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF463C32)
                            .withValues(alpha: isDark ? 0.28 : 0.10),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final option in options)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (option != selected) {
                          HapticFeedback.selectionClick();
                          onChanged(option);
                        }
                      },
                      child: Center(
                        child: itemBuilder != null
                            ? itemBuilder!(
                                option,
                                option == selected,
                                option == selected
                                    ? (isDark ? Colors.white : AppColors.ink)
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                              )
                            : AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 200),
                                style:
                                    (Theme.of(context).textTheme.labelLarge ??
                                            const TextStyle())
                                        .copyWith(
                                          fontSize: fontSize,
                                          fontWeight: option == selected
                                              ? FontWeight.w800
                                              : FontWeight.w700,
                                          color: option == selected
                                              ? (isDark
                                                    ? Colors.white
                                                    : AppColors.ink)
                                              : Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                        ),
                                child: Text(
                                  labelBuilder!(option),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
