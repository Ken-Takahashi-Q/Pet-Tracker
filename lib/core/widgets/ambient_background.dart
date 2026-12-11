import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Warm 160-degree gradient backdrop with soft sage and peach ambient blobs
/// in both light and dark modes so Liquid Glass surfaces always have depth.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: const Alignment(-0.7, -1.0),
                        end: const Alignment(0.7, 1.0),
                        stops: const [0.0, 0.5, 1.0],
                        colors: isDark
                            ? const [
                                Color(0xFF161917),
                                AppColors.darkBackground,
                                Color(0xFF1E1916),
                              ]
                            : const [
                                AppColors.bgTop,
                                AppColors.bgMid,
                                AppColors.bgBottom,
                              ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -60,
                  top: 70,
                  child: IgnorePointer(
                    child: Container(
                      width: 220,
                      height: 220,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.blobSage.withValues(
                          alpha: isDark ? 0.16 : 0.45,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.blobSage.withValues(
                              alpha: isDark ? 0.16 : 0.45,
                            ),
                            blurRadius: 60,
                            spreadRadius: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: -70,
                  bottom: 140,
                  child: IgnorePointer(
                    child: Container(
                      width: 260,
                      height: 260,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.blobPeach.withValues(
                          alpha: isDark ? 0.14 : 0.30,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.blobPeach.withValues(
                              alpha: isDark ? 0.14 : 0.30,
                            ),
                            blurRadius: 72,
                            spreadRadius: 24,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}
