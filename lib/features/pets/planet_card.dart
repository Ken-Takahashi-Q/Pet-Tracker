import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';

/// Shows the planet card full screen. Tap anywhere (or the X) to close.
///
/// [friendCount] is the number of pets of the same type already on the planet
/// (needs a backend); when it is null the card falls back to [friendNames]
/// (the household's own pets of that type), then to a plain welcome line.
Future<void> showPlanetCard(
  BuildContext context, {
  required Pet pet,
  int? friendCount,
  List<String> friendNames = const [],
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 320),
    transitionBuilder: (context, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (context, _, _) => PlanetCard(
      pet: pet,
      friendCount: friendCount,
      friendNames: friendNames,
    ),
  );
}

class PlanetCard extends ConsumerWidget {
  const PlanetCard({
    super.key,
    required this.pet,
    this.friendCount,
    this.friendNames = const [],
  });

  final Pet pet;
  final int? friendCount;
  final List<String> friendNames;

  static const Color _ink = Color(0xFF3A3345);
  static const Color _body = Color(0xFF5A5268);
  static const Color _tag = Color(0xFF6E6584);
  static const List<Color> _friendColors = [
    Color(0xFFF6A5A5),
    Color(0xFFF9E3A0),
    Color(0xFFBFE3B4),
    Color(0xFFA8D4F0),
    Color(0xFFC9B8F0),
  ];

  static String _thousands(int n) => n.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final planet = s.planetName(pet.species);
    final count = friendCount;
    final String bodyText;
    if (count != null && count > 0) {
      bodyText = s.planetFriendsBody(_thousands(count), planet, pet.name);
    } else if (friendNames.isNotEmpty) {
      bodyText = s.planetWithFamily(pet.name, friendNames.join(', '), planet);
    } else {
      bodyText = s.planetWelcome(planet);
    }

    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pop(),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFCFE6F5), Color(0xFFE9E4F5), Color(0xFFFFF3E6)],
              stops: [0.0, 0.45, 1.0],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: IconButton(
                      tooltip: 'Close',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.7),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, color: _ink),
                    ),
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: 350,
                            height: 300,
                            child: Semantics(
                              label: 'Rainbow and clouds',
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: _PlanetScenePainter(),
                                    ),
                                  ),
                                  Positioned(
                                    left: 105,
                                    top: 100,
                                    child: Container(
                                      width: 140,
                                      height: 140,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white,
                                        boxShadow: [
                                          BoxShadow(
                                            color: _tag.withValues(alpha: 0.25),
                                            blurRadius: 20,
                                            offset: const Offset(0, 8),
                                          ),
                                        ],
                                      ),
                                      padding: const EdgeInsets.all(6),
                                      child: PetAvatarArt(
                                        species: pet.species,
                                        photoRef: pet.photoRef,
                                        size: 128,
                                        borderRadius: 64,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            s.planetTag(planet).toUpperCase(),
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: _tag,
                                ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          s.planetJoined(pet.name, planet),
                          textAlign: TextAlign.center,
                          style: AppTheme.headingStyle(
                            fontSize: 28,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          bodyText,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(color: _body, height: 1.5),
                        ),
                        if (count != null && count > 0) ...[
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 30.0 + (_friendColors.length - 1) * 21,
                                height: 30,
                                child: Stack(
                                  children: [
                                    for (
                                      var i = 0;
                                      i < _friendColors.length;
                                      i++
                                    )
                                      Positioned(
                                        left: i * 21.0,
                                        child: Container(
                                          width: 30,
                                          height: 30,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: _friendColors[i],
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 2,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.pets_rounded,
                                            size: 14,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (count > _friendColors.length) ...[
                                const SizedBox(width: 10),
                                Text(
                                  '+${_thousands(count - _friendColors.length)}',
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF6B6377),
                                      ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Text(
                      s.tapAnywhereToClose,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF6B6377),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Rainbow, clouds and sparkles, drawn in a 350 x 300 box (the pet photo sits
/// over the centre of the rainbow).
class _PlanetScenePainter extends CustomPainter {
  static const List<Color> _rainbow = [
    Color(0xFFF6A5A5),
    Color(0xFFF8C99A),
    Color(0xFFF9E3A0),
    Color(0xFFBFE3B4),
    Color(0xFFA8D4F0),
    Color(0xFFC9B8F0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const center = Offset(175, 230);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < _rainbow.length; i++) {
      arc.color = _rainbow[i];
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 150.0 - i * 10),
        math.pi,
        math.pi,
        false,
        arc,
      );
    }

    _cloud(canvas, const Offset(48, 232), 1.0, 1.0);
    _cloud(canvas, const Offset(306, 226), 0.9, 1.0);
    _cloud(canvas, const Offset(175, 262), 1.5, 1.0);
    _cloud(canvas, const Offset(70, 60), 0.6, 0.9);
    _cloud(canvas, const Offset(290, 40), 0.5, 0.85);

    _sparkle(canvas, const Offset(30, 120), 0.9, const Color(0xFFFBE59A));
    _sparkle(canvas, const Offset(322, 110), 0.7, const Color(0xFFFBE59A));
    _sparkle(canvas, const Offset(120, 28), 0.6, Colors.white);
    _sparkle(canvas, const Offset(240, 18), 0.8, const Color(0xFFFBE59A));
    _sparkle(canvas, const Offset(330, 170), 0.5, Colors.white);
  }

  void _cloud(Canvas canvas, Offset at, double scale, double opacity) {
    final paint = Paint()..color = Colors.white.withValues(alpha: opacity);
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(scale)
      ..drawOval(
        Rect.fromCenter(center: const Offset(0, 14), width: 92, height: 32),
        paint,
      )
      ..drawCircle(const Offset(-18, 6), 16, paint)
      ..drawCircle(const Offset(6, -2), 22, paint)
      ..drawCircle(const Offset(28, 8), 14, paint)
      ..restore();
  }

  void _sparkle(Canvas canvas, Offset at, double scale, Color color) {
    final path = Path()
      ..moveTo(0, -10)
      ..lineTo(2.5, -2.5)
      ..lineTo(10, 0)
      ..lineTo(2.5, 2.5)
      ..lineTo(0, 10)
      ..lineTo(-2.5, 2.5)
      ..lineTo(-10, 0)
      ..lineTo(-2.5, -2.5)
      ..close();
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(scale)
      ..drawPath(path, Paint()..color = color)
      ..restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
