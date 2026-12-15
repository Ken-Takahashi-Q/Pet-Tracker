import 'package:material_ui/material_ui.dart';

import 'glass_surface.dart';

/// Pulsing placeholder rectangle used across loading skeletons.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 12,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFF463C32).withValues(alpha: 0.10);

    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.95).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: baseColor,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      ),
    );
  }
}

/// Compact pill placeholder shown in the top-left Home switcher chip while loading.
class HomeChipSkeleton extends StatelessWidget {
  const HomeChipSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const SkeletonBox(width: 72, height: 14, borderRadius: 7);
  }
}

/// Skeleton layout matching the Today tab (greeting, pet carousel, care card).
class TodayLoadingSkeleton extends StatelessWidget {
  const TodayLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
      children: [
        const SkeletonBox(width: 190, height: 28, borderRadius: 10),
        const SizedBox(height: 8),
        const SkeletonBox(width: 150, height: 15, borderRadius: 8),
        const SizedBox(height: 22),
        Center(
          child: GlassSurface(
            borderRadius: 28,
            enableBlur: false,
            padding: const EdgeInsets.all(20),
            child: Column(
              children: const [
                SkeletonBox(width: 96, height: 96, borderRadius: 48),
                SizedBox(height: 14),
                SkeletonBox(width: 130, height: 20, borderRadius: 8),
                SizedBox(height: 6),
                SkeletonBox(width: 90, height: 14, borderRadius: 7),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        GlassSurface(
          borderRadius: 28,
          enableBlur: false,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              SkeletonBox(width: 120, height: 18, borderRadius: 8),
              SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: SkeletonBox(height: 54, borderRadius: 16),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: SkeletonBox(height: 54, borderRadius: 16),
                  ),
                ],
              ),
              SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: SkeletonBox(height: 54, borderRadius: 16),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: SkeletonBox(height: 54, borderRadius: 16),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Skeleton layout matching the Pets tab.
class PetsLoadingSkeleton extends StatelessWidget {
  const PetsLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
      children: [
        const SkeletonBox(width: 140, height: 28, borderRadius: 10),
        const SizedBox(height: 16),
        for (var i = 0; i < 3; i++) ...[
          GlassSurface(
            borderRadius: 24,
            enableBlur: false,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: const [
                SkeletonBox(width: 64, height: 64, borderRadius: 20),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 130, height: 18, borderRadius: 8),
                      SizedBox(height: 8),
                      SkeletonBox(width: 180, height: 13, borderRadius: 7),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// Skeleton layout matching Timeline / Costs list screens.
class ListLoadingSkeleton extends StatelessWidget {
  const ListLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 112),
      children: [
        const SkeletonBox(width: 160, height: 28, borderRadius: 10),
        const SizedBox(height: 14),
        GlassSurface(
          borderRadius: 24,
          enableBlur: false,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              SkeletonBox(width: 140, height: 16, borderRadius: 8),
              SizedBox(height: 12),
              SkeletonBox(width: 220, height: 26, borderRadius: 10),
              SizedBox(height: 10),
              SkeletonBox(height: 14, borderRadius: 7),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < 3; i++) ...[
          GlassSurface(
            borderRadius: 22,
            enableBlur: false,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: const [
                SkeletonBox(width: 44, height: 44, borderRadius: 14),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 150, height: 16, borderRadius: 8),
                      SizedBox(height: 6),
                      SkeletonBox(width: 100, height: 12, borderRadius: 6),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// Skeleton layout shown on HouseholdScreen while switching between homes.
class HouseholdDetailSkeleton extends StatelessWidget {
  const HouseholdDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSurface(
          borderRadius: 20,
          enableBlur: false,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 90, height: 12, borderRadius: 6),
              SizedBox(height: 8),
              SkeletonBox(width: 160, height: 20, borderRadius: 8),
            ],
          ),
        ),
        const SizedBox(height: 10),
        GlassSurface(
          borderRadius: 20,
          enableBlur: false,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 120, height: 12, borderRadius: 6),
              SizedBox(height: 6),
              SkeletonBox(width: 210, height: 11, borderRadius: 6),
              SizedBox(height: 10),
              SkeletonBox(height: 40, borderRadius: 14),
            ],
          ),
        ),
        const SizedBox(height: 10),
        GlassSurface(
          borderRadius: 24,
          enableBlur: false,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SkeletonBox(width: 110, height: 18, borderRadius: 8),
              const SizedBox(height: 12),
              for (var i = 0; i < 2; i++) ...[
                const Row(
                  children: [
                    SkeletonBox(width: 36, height: 36, borderRadius: 18),
                    SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBox(width: 120, height: 14, borderRadius: 7),
                          SizedBox(height: 6),
                          SkeletonBox(width: 160, height: 11, borderRadius: 6),
                        ],
                      ),
                    ),
                    SkeletonBox(width: 56, height: 22, borderRadius: 11),
                  ],
                ),
                if (i == 0) const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
