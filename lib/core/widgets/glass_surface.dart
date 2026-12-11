import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Unified Liquid Glass surface primitive used across cards, chips, headers,
/// and sheets: backdrop blur, multi-stop specular gradient, luminous rim, and
/// soft layered shadow.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.padding,
    this.fillAlpha = 0.52,
    this.blurSigma = 24,
    this.color,
    this.showSpecularRim = true,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double fillAlpha;
  final double blurSigma;
  final Color? color;
  final bool showSpecularRim;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.20)
        : Colors.white.withValues(alpha: 0.86);

    final decoration = color != null
        ? BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: borderColor, width: 1.2),
          )
        : BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.45, 1.0],
              colors: isDark
                  ? [
                      Colors.white.withValues(alpha: 0.15),
                      Colors.white.withValues(alpha: 0.06),
                      Colors.white.withValues(alpha: 0.10),
                    ]
                  : [
                      Colors.white.withValues(
                        alpha: (fillAlpha + 0.20).clamp(0.0, 0.92),
                      ),
                      Colors.white.withValues(
                        alpha: (fillAlpha - 0.16).clamp(0.0, 0.85),
                      ),
                      Colors.white.withValues(alpha: fillAlpha),
                    ],
            ),
            border: Border.all(color: borderColor, width: 1.2),
          );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color:
                const Color(0xFF463C32).withValues(alpha: isDark ? 0.36 : 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: isDark ? 0.04 : 0.45),
            blurRadius: 8,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            decoration: decoration,
            child: Stack(
              children: [
                if (showSpecularRim)
                  Positioned(
                    left: 16,
                    right: 16,
                    top: 0.8,
                    child: IgnorePointer(
                      child: Container(
                        height: 1.2,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(1),
                          gradient: LinearGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.0),
                              Colors.white.withValues(
                                alpha: isDark ? 0.26 : 0.88,
                              ),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (padding != null)
                  Padding(padding: padding!, child: child)
                else
                  child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
