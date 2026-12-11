import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Crisp 4-color vector Google "G" mark rendered without network/asset deps.
class GoogleLogoMark extends StatelessWidget {
  const GoogleLogoMark({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GoogleLogoPainter(),
      ),
    );
  }
}

/// Circular white badge housing [GoogleLogoMark].
class GoogleLogoBadge extends StatelessWidget {
  const GoogleLogoBadge({super.key, this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
      ),
      alignment: Alignment.center,
      child: GoogleLogoMark(size: size * 0.68),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  static const Color _blue = Color(0xFF4285F4);
  static const Color _red = Color(0xFFEA4335);
  static const Color _yellow = Color(0xFFFBBC05);
  static const Color _green = Color(0xFF34A853);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final center = Offset(size.width / 2, size.height / 2);
    final strokeWidth = s * 0.21;
    final radius = (s - strokeWidth) / 2;
    final arcRect = Rect.fromCircle(center: center, radius: radius);

    Paint arcPaint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = true;

    // Red top arc
    canvas.drawArc(
      arcRect,
      -math.pi * 0.80,
      math.pi * 0.60,
      false,
      arcPaint(_red),
    );

    // Yellow left arc
    canvas.drawArc(
      arcRect,
      math.pi * 0.80,
      math.pi * 0.42,
      false,
      arcPaint(_yellow),
    );

    // Green bottom arc
    canvas.drawArc(
      arcRect,
      math.pi * 0.14,
      math.pi * 0.68,
      false,
      arcPaint(_green),
    );

    // Blue right-bottom arc + horizontal crossbar
    canvas.drawArc(
      arcRect,
      -0.06,
      math.pi * 0.24,
      false,
      arcPaint(_blue),
    );

    final barPaint = Paint()
      ..color = _blue
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final barHeight = strokeWidth * 0.92;
    final barTop = center.dy - barHeight / 2;
    final barRight = center.dx + s * 0.48;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTRB(center.dx - s * 0.02, barTop, barRight, barTop + barHeight),
        topRight: Radius.circular(barHeight * 0.35),
        bottomRight: Radius.circular(barHeight * 0.35),
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
