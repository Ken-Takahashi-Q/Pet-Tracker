import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'pet_photo_image.dart';

/// Custom-drawn vector portraits matching the `.dc.html` artboards for
/// Dog, Cat, Rabbit, Bird, Hamster, Fish, and Other species, or a picked pet
/// photo if set.
class PetAvatarArt extends StatelessWidget {
  const PetAvatarArt({
    super.key,
    required this.species,
    this.photoRef,
    this.size = 132,
    this.borderRadius,
  });

  final String species;
  final String? photoRef;
  final double size;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? size / 2;
    final vectorPortrait = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _PetPortraitPainter(species.trim().toLowerCase()),
      ),
    );
    final ref = photoRef?.trim();
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ref != null && ref.isNotEmpty
          ? buildPetPhotoImage(
              ref,
              width: size,
              height: size,
              fallback: vectorPortrait,
            )
          : vectorPortrait,
    );
  }
}

class _PetPortraitPainter extends CustomPainter {
  const _PetPortraitPainter(this.species);

  final String species;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100.0;
    canvas.save();
    canvas.scale(s, s);

    switch (species) {
      case 'cat':
        _paintCat(canvas);
      case 'rabbit':
        _paintRabbit(canvas);
      case 'bird':
        _paintBird(canvas);
      case 'hamster':
        _paintHamster(canvas);
      case 'fish':
        _paintFish(canvas);
      case 'dog':
        _paintDog(canvas);
      default:
        _paintOther(canvas);
    }

    canvas.restore();
  }

  void _paintDog(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()..color = const Color(0xFFCFE3D6),
    );
    // Shoulders
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 102), width: 80, height: 60),
      Paint()..color = const Color(0xFFD9A066),
    );
    // Floppy ears
    _drawRotatedOval(
      canvas,
      center: const Offset(26, 42),
      width: 18,
      height: 34,
      angleDeg: 18,
      color: const Color(0xFFB97D45),
    );
    _drawRotatedOval(
      canvas,
      center: const Offset(74, 42),
      width: 18,
      height: 34,
      angleDeg: -18,
      color: const Color(0xFFB97D45),
    );
    // Head
    canvas.drawCircle(
      const Offset(50, 52),
      27,
      Paint()..color = const Color(0xFFE6B07A),
    );
    // Muzzle
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 63), width: 28, height: 20),
      Paint()..color = const Color(0xFFF6E3CC),
    );
    // Eyes
    final inkPaint = Paint()..color = AppColors.ink;
    canvas.drawCircle(const Offset(40, 48), 3.2, inkPaint);
    canvas.drawCircle(const Offset(60, 48), 3.2, inkPaint);
    // Nose
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 57), width: 10, height: 7),
      inkPaint,
    );
    // Happy tongue
    final tongue = Path()
      ..moveTo(45, 67)
      ..quadraticBezierTo(50, 76, 55, 67)
      ..close();
    canvas.drawPath(tongue, Paint()..color = const Color(0xFFE88A8A));
  }

  void _paintCat(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()..color = const Color(0xFFDDE3F2),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 102), width: 80, height: 60),
      Paint()..color = const Color(0xFF8E97A6),
    );
    final furPaint = Paint()..color = const Color(0xFFA9B0BA);
    // Pointed ears
    canvas.drawPath(
      Path()
        ..moveTo(24, 44)
        ..lineTo(28, 14)
        ..lineTo(46, 30)
        ..close(),
      furPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(76, 44)
        ..lineTo(72, 14)
        ..lineTo(54, 30)
        ..close(),
      furPaint,
    );
    final innerEar = Paint()..color = const Color(0xFFF0B8B8);
    canvas.drawPath(
      Path()
        ..moveTo(30, 34)
        ..lineTo(31, 22)
        ..lineTo(40, 30)
        ..close(),
      innerEar,
    );
    canvas.drawPath(
      Path()
        ..moveTo(70, 34)
        ..lineTo(69, 22)
        ..lineTo(60, 30)
        ..close(),
      innerEar,
    );
    // Head
    canvas.drawCircle(const Offset(50, 54), 27, furPaint);
    // Green eyes + vertical pupils
    final eyePaint = Paint()..color = const Color(0xFF9CCFAB);
    final pupilPaint = Paint()..color = AppColors.ink;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(40, 50), width: 9, height: 11),
      eyePaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(60, 50), width: 9, height: 11),
      eyePaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(40, 50), width: 3.2, height: 9),
      pupilPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(60, 50), width: 3.2, height: 9),
      pupilPaint,
    );
    // Pink nose
    canvas.drawPath(
      Path()
        ..moveTo(46, 60)
        ..lineTo(54, 60)
        ..lineTo(50, 65)
        ..close(),
      Paint()..color = const Color(0xFFE88A8A),
    );
    // Whiskers
    final whisker = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(20, 58), const Offset(36, 58), whisker);
    canvas.drawLine(const Offset(20, 64), const Offset(35, 61), whisker);
    canvas.drawLine(const Offset(80, 58), const Offset(64, 58), whisker);
    canvas.drawLine(const Offset(80, 64), const Offset(65, 61), whisker);
  }

  void _paintRabbit(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()..color = const Color(0xFFF3E8EE),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 102), width: 76, height: 56),
      Paint()..color = const Color(0xFFE7DCE0),
    );
    final fur = Paint()..color = const Color(0xFFFBF7F4);
    final earInner = Paint()..color = const Color(0xFFF2C2CE);
    // Tall ears
    _drawRotatedOval(
      canvas,
      center: const Offset(38, 28),
      width: 14,
      height: 36,
      angleDeg: -8,
      color: const Color(0xFFFBF7F4),
    );
    _drawRotatedOval(
      canvas,
      center: const Offset(62, 28),
      width: 14,
      height: 36,
      angleDeg: 8,
      color: const Color(0xFFFBF7F4),
    );
    _drawRotatedOval(
      canvas,
      center: const Offset(38, 29),
      width: 7,
      height: 24,
      angleDeg: -8,
      color: earInner.color,
    );
    _drawRotatedOval(
      canvas,
      center: const Offset(62, 29),
      width: 7,
      height: 24,
      angleDeg: 8,
      color: earInner.color,
    );
    // Head
    canvas.drawCircle(const Offset(50, 58), 25, fur);
    // Rosy cheeks
    final cheek = Paint()..color = const Color(0xFFF6C6CE);
    canvas.drawCircle(const Offset(34, 63), 4.5, cheek);
    canvas.drawCircle(const Offset(66, 63), 4.5, cheek);
    // Eyes & nose
    final ink = Paint()..color = AppColors.ink;
    canvas.drawCircle(const Offset(41, 55), 3.0, ink);
    canvas.drawCircle(const Offset(59, 55), 3.0, ink);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 62), width: 7, height: 5),
      Paint()..color = const Color(0xFFE88A8A),
    );
  }

  void _paintBird(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()..color = const Color(0xFFF6F0D8),
    );
    // Round body
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 64), width: 58, height: 64),
      Paint()..color = const Color(0xFF8CC5B0),
    );
    // Belly patch
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 74), width: 38, height: 38),
      Paint()..color = const Color(0xFFF8E8AE),
    );
    // Crest feather
    _drawRotatedOval(
      canvas,
      center: const Offset(48, 26),
      width: 10,
      height: 18,
      angleDeg: -14,
      color: const Color(0xFFF4A582),
    );
    // Eyes
    final ink = Paint()..color = AppColors.ink;
    canvas.drawCircle(const Offset(40, 48), 3.3, ink);
    canvas.drawCircle(const Offset(60, 48), 3.3, ink);
    // Beak
    canvas.drawPath(
      Path()
        ..moveTo(45, 53)
        ..lineTo(55, 53)
        ..lineTo(50, 62)
        ..close(),
      Paint()..color = const Color(0xFFF09848),
    );
  }

  void _paintHamster(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()..color = const Color(0xFFF7EBDD),
    );
    // Chubby body
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 100), width: 84, height: 58),
      Paint()..color = const Color(0xFFE2A66B),
    );
    // Round ears
    const earOuter = Color(0xFFD99559);
    final earInner = Paint()..color = const Color(0xFFF2C2CE);
    canvas.drawCircle(const Offset(29, 34), 9, Paint()..color = earOuter);
    canvas.drawCircle(const Offset(71, 34), 9, Paint()..color = earOuter);
    canvas.drawCircle(const Offset(29, 34), 5, earInner);
    canvas.drawCircle(const Offset(71, 34), 5, earInner);
    // Wide head with puffy cheeks
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 57), width: 62, height: 52),
      Paint()..color = const Color(0xFFEDB57C),
    );
    // Cream face mask
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 66), width: 44, height: 30),
      Paint()..color = const Color(0xFFFBF1E4),
    );
    // Rosy cheeks
    final cheek = Paint()..color = const Color(0xFFF6C6CE);
    canvas.drawCircle(const Offset(30, 64), 5, cheek);
    canvas.drawCircle(const Offset(70, 64), 5, cheek);
    // Eyes & nose
    final ink = Paint()..color = AppColors.ink;
    canvas.drawCircle(const Offset(40, 52), 3.2, ink);
    canvas.drawCircle(const Offset(60, 52), 3.2, ink);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 60), width: 6, height: 4.5),
      Paint()..color = const Color(0xFFE88A8A),
    );
    // Tiny buck teeth
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(47.5, 64, 5, 4.5),
        const Radius.circular(1),
      ),
      Paint()..color = Colors.white,
    );
  }

  void _paintFish(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()..color = const Color(0xFFDCEEF3),
    );
    // Bubbles
    final bubble = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(const Offset(78, 22), 4, bubble);
    canvas.drawCircle(const Offset(86, 34), 2.6, bubble);
    canvas.drawCircle(const Offset(72, 12), 2.2, bubble);
    // Tail fin
    canvas.drawPath(
      Path()
        ..moveTo(30, 56)
        ..lineTo(10, 40)
        ..quadraticBezierTo(15, 56, 10, 72)
        ..close(),
      Paint()..color = const Color(0xFFF09848),
    );
    // Top fin
    canvas.drawPath(
      Path()
        ..moveTo(42, 38)
        ..quadraticBezierTo(52, 24, 64, 36)
        ..close(),
      Paint()..color = const Color(0xFFF09848),
    );
    // Body
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(54, 56), width: 56, height: 40),
      Paint()..color = const Color(0xFFF4A582),
    );
    // Belly stripe
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(56, 64), width: 36, height: 16),
      Paint()..color = const Color(0xFFF8E8AE),
    );
    // Side fin
    _drawRotatedOval(
      canvas,
      center: const Offset(52, 62),
      width: 8,
      height: 14,
      angleDeg: -40,
      color: const Color(0xFFF09848),
    );
    // Eye
    canvas.drawCircle(const Offset(70, 50), 5, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(71, 50), 3, Paint()..color = AppColors.ink);
    // Smile
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(76, 58), width: 8, height: 6),
      0.2,
      2.2,
      false,
      Paint()
        ..color = AppColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintOther(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()..color = const Color(0xFFEFE9E0),
    );
    // Cute paw print badge
    final paw = Paint()..color = AppColors.peach;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 60), width: 34, height: 28),
      paw,
    );
    canvas.drawCircle(const Offset(33, 41), 7, paw);
    canvas.drawCircle(const Offset(45, 33), 7, paw);
    canvas.drawCircle(const Offset(57, 33), 7, paw);
    canvas.drawCircle(const Offset(68, 41), 7, paw);
  }

  void _drawRotatedOval(
    Canvas canvas, {
    required Offset center,
    required double width,
    required double height,
    required double angleDeg,
    required Color color,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angleDeg * math.pi / 180.0);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: width, height: height),
      Paint()..color = color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PetPortraitPainter oldDelegate) {
    return oldDelegate.species != species;
  }
}
