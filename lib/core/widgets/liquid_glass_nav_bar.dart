import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'animated_interactions.dart';

/// Floating Liquid Glass bottom navigation capsule with a fluid sliding glass
/// droplet indicator, specular top rim, animated tab icons, and a glossy
/// center `+` action orb.
class LiquidGlassNavBar extends StatefulWidget {
  const LiquidGlassNavBar({
    super.key,
    required this.selectedIndex,
    required this.onTabSelected,
    required this.onAddPressed,
    this.isAddOpen = false,
    this.labels = const ['Today', 'Timeline', 'Costs', 'Pets'],
  });

  final int selectedIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onAddPressed;
  final bool isAddOpen;
  final List<String> labels;

  @override
  State<LiquidGlassNavBar> createState() => _LiquidGlassNavBarState();
}

class _LiquidGlassNavBarState extends State<LiquidGlassNavBar> {
  static const double _capsuleHeight = 70;
  static const double _centerZoneWidth = 68;
  static const double _horizontalPadding = 8;

  static const List<(IconData, IconData)> _tabIcons = [
    (Icons.check_rounded, Icons.check_circle_rounded),
    (Icons.timeline_rounded, Icons.auto_stories_rounded),
    (Icons.payments_outlined, Icons.payments_rounded),
    (Icons.favorite_border_rounded, Icons.favorite_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          height: _capsuleHeight,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(35),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF463C32)
                    .withValues(alpha: isDark ? 0.42 : 0.14),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: isDark ? 0.05 : 0.55),
                blurRadius: 12,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(35),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(35),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.45, 1.0],
                    colors: isDark
                        ? [
                            Colors.white.withValues(alpha: 0.16),
                            Colors.white.withValues(alpha: 0.07),
                            Colors.white.withValues(alpha: 0.11),
                          ]
                        : [
                            Colors.white.withValues(alpha: 0.72),
                            Colors.white.withValues(alpha: 0.36),
                            Colors.white.withValues(alpha: 0.52),
                          ],
                  ),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.22)
                        : Colors.white.withValues(alpha: 0.88),
                    width: 1.2,
                  ),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: _horizontalPadding),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final innerWidth = constraints.maxWidth;
                    final tabWidth = ((innerWidth - _centerZoneWidth) / 4)
                        .clamp(0.0, double.infinity);
                    final dropletLeft = _dropletLeftFor(
                      widget.selectedIndex,
                      tabWidth,
                    );

                    return Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        // Specular top inner rim gleam
                        Positioned(
                          left: 20,
                          right: 20,
                          top: 1,
                          child: IgnorePointer(
                            child: Container(
                              height: 1.5,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(1),
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.white.withValues(alpha: 0.0),
                                    Colors.white.withValues(
                                      alpha: isDark ? 0.3 : 0.9,
                                    ),
                                    Colors.white.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Fluid sliding liquid-glass droplet pill
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 340),
                          curve: Curves.easeOutBack,
                          left: dropletLeft,
                          top: 6,
                          bottom: 6,
                          width: tabWidth,
                          child: _LiquidDropletPill(isDark: isDark),
                        ),

                        // Tab items + center glossy '+' orb sitting above droplet
                        Positioned.fill(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < 2; i++)
                                SizedBox(
                                  width: tabWidth,
                                  child: _LiquidTabItem(
                                    icon: _tabIcons[i].$1,
                                    selectedIcon: _tabIcons[i].$2,
                                    label: widget.labels[i],
                                    selected: widget.selectedIndex == i,
                                    isDark: isDark,
                                    onTap: () {
                                      if (widget.selectedIndex != i) {
                                        HapticFeedback.selectionClick();
                                        widget.onTabSelected(i);
                                      }
                                    },
                                  ),
                                ),
                              SizedBox(
                                width: _centerZoneWidth,
                                child: Center(
                                  child: _GlossyPlusOrb(
                                    isOpen: widget.isAddOpen,
                                    onTap: widget.onAddPressed,
                                  ),
                                ),
                              ),
                              for (var i = 2; i < 4; i++)
                                SizedBox(
                                  width: tabWidth,
                                  child: _LiquidTabItem(
                                    icon: _tabIcons[i].$1,
                                    selectedIcon: _tabIcons[i].$2,
                                    label: widget.labels[i],
                                    selected: widget.selectedIndex == i,
                                    isDark: isDark,
                                    onTap: () {
                                      if (widget.selectedIndex != i) {
                                        HapticFeedback.selectionClick();
                                        widget.onTabSelected(i);
                                      }
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double _dropletLeftFor(int index, double tabWidth) {
    final clamped = index.clamp(0, 3);
    if (clamped < 2) {
      return clamped * tabWidth;
    }
    return clamped * tabWidth + _centerZoneWidth;
  }
}

class _LiquidDropletPill extends StatelessWidget {
  const _LiquidDropletPill({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(27),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: 0.24),
                  Colors.white.withValues(alpha: 0.12),
                ]
              : [
                  Colors.white.withValues(alpha: 0.92),
                  Colors.white.withValues(alpha: 0.64),
                ],
        ),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.30)
              : Colors.white.withValues(alpha: 0.96),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF463C32).withValues(alpha: isDark ? 0.26 : 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
    );
  }
}

class _LiquidTabItem extends StatelessWidget {
  const _LiquidTabItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColor = isDark ? Colors.white : AppColors.ink;
    final inactiveColor =
        isDark ? Colors.white.withValues(alpha: 0.65) : AppColors.navInk;
    final color = selected ? activeColor : inactiveColor;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedSlide(
              offset: selected ? const Offset(0, -0.05) : Offset.zero,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: AnimatedScale(
                scale: selected ? 1.12 : 1.0,
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutBack,
                child: Icon(
                  selected ? selectedIcon : icon,
                  size: 22,
                  color: color,
                ),
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                color: color,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlossyPlusOrb extends StatelessWidget {
  const _GlossyPlusOrb({
    required this.isOpen,
    required this.onTap,
  });

  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      pressedScale: 0.90,
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.ctaStart, AppColors.ctaEnd],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.92),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFC86E50).withValues(alpha: 0.42),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Top glossy glass highlight
            Positioned(
              top: 3,
              left: 8,
              right: 8,
              height: 20,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: 0.62),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            AnimatedRotation(
              turns: isOpen ? 0.125 : 0.0,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              child: Text(
                '+',
                style: AppTheme.headingStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w500,
                  color: AppColors.ink,
                ).copyWith(height: 1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
