import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Real-time Gaussian frosted glass surface used across cards, chips, headers,
/// and sheets with lightweight translucent tinting and subtle border framing.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.padding,
    this.fillAlpha = 0.42,
    this.blurSigma = 12,
    this.enableBlur = true,
    this.color,
    this.borderColor,
    this.showSpecularRim = false,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double fillAlpha;
  final double blurSigma;
  final bool enableBlur;
  final Color? color;
  final Color? borderColor;
  final bool showSpecularRim;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBorderColor = borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.68));
    final borderWidth = borderColor != null ? 1.5 : 1.0;

    final frostedFill = color ??
        (isDark
            ? const Color(0xFF1F1D1A)
                .withValues(alpha: (fillAlpha * 1.1).clamp(0.32, 0.62))
            : Colors.white
                .withValues(alpha: (fillAlpha * 0.72).clamp(0.24, 0.56)));

    final innerSurface = Container(
      decoration: BoxDecoration(
        color: frostedFill,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: effectiveBorderColor, width: borderWidth),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: padding != null
            ? Padding(padding: padding!, child: child)
            : child,
      ),
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color:
                const Color(0xFF463C32).withValues(alpha: isDark ? 0.28 : 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: enableBlur
            ? BackdropFilter.grouped(
                filter: ImageFilter.blur(
                  sigmaX: blurSigma,
                  sigmaY: blurSigma,
                  tileMode: TileMode.clamp,
                ),
                child: innerSurface,
              )
            : innerSurface,
      ),
    );
  }
}
