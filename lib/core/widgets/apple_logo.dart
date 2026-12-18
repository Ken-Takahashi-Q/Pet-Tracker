import 'package:material_ui/material_ui.dart';

/// Monochrome Apple logo mark painted with crisp cubic Beziers for
/// Sign in with Apple buttons.
class AppleLogoMark extends StatelessWidget {
  const AppleLogoMark({super.key, this.size = 20, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _AppleLogoPainter(color: color)),
    );
  }
}

class _AppleLogoPainter extends CustomPainter {
  const _AppleLogoPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Normalized to a 24x24 viewBox matching standard Apple silhouette geometry.
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;

    final body = Path()
      ..moveTo(16.365 * sx, 12.660 * sy)
      ..cubicTo(
        16.338 * sx,
        9.936 * sy,
        18.590 * sx,
        8.622 * sy,
        18.693 * sx,
        8.558 * sy,
      )
      ..cubicTo(
        17.420 * sx,
        6.701 * sy,
        15.444 * sx,
        6.453 * sy,
        14.749 * sx,
        6.425 * sy,
      )
      ..cubicTo(
        13.088 * sx,
        6.256 * sy,
        11.482 * sx,
        7.419 * sy,
        10.638 * sx,
        7.419 * sy,
      )
      ..cubicTo(
        9.778 * sx,
        7.419 * sy,
        8.474 * sx,
        6.445 * sy,
        7.071 * sx,
        6.473 * sy,
      )
      ..cubicTo(
        5.256 * sx,
        6.501 * sy,
        3.568 * sx,
        7.535 * sy,
        2.637 * sx,
        9.152 * sy,
      )
      ..cubicTo(
        0.725 * sx,
        12.464 * sy,
        2.150 * sx,
        17.340 * sy,
        3.988 * sx,
        20.002 * sy,
      )
      ..cubicTo(
        4.906 * sx,
        21.309 * sy,
        5.983 * sx,
        22.772 * sy,
        7.391 * sx,
        22.720 * sy,
      )
      ..cubicTo(
        8.765 * sx,
        22.665 * sy,
        9.281 * sx,
        21.842 * sy,
        10.941 * sx,
        21.842 * sy,
      )
      ..cubicTo(
        12.587 * sx,
        21.842 * sy,
        13.067 * sx,
        22.720 * sy,
        14.499 * sx,
        22.688 * sy,
      )
      ..cubicTo(
        15.975 * sx,
        22.665 * sy,
        16.905 * sx,
        21.366 * sy,
        17.795 * sx,
        20.049 * sy,
      )
      ..cubicTo(
        18.856 * sx,
        18.516 * sy,
        19.286 * sx,
        17.015 * sy,
        19.307 * sx,
        16.938 * sy,
      )
      ..cubicTo(
        19.272 * sx,
        16.924 * sy,
        16.397 * sx,
        15.826 * sy,
        16.365 * sx,
        12.660 * sy,
      )
      ..close();

    final leaf = Path()
      ..moveTo(13.681 * sx, 4.644 * sy)
      ..cubicTo(
        14.426 * sx,
        3.729 * sy,
        14.933 * sx,
        2.480 * sy,
        14.792 * sx,
        1.210 * sy,
      )
      ..cubicTo(
        13.713 * sx,
        1.255 * sy,
        12.371 * sx,
        1.946 * sy,
        11.601 * sx,
        2.842 * sy,
      )
      ..cubicTo(
        10.919 * sx,
        3.631 * sy,
        10.312 * sx,
        4.922 * sy,
        10.471 * sx,
        6.161 * sy,
      )
      ..cubicTo(
        11.678 * sx,
        6.254 * sy,
        12.922 * sx,
        5.545 * sy,
        13.681 * sx,
        4.644 * sy,
      )
      ..close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    canvas.drawPath(body, paint);
    canvas.drawPath(leaf, paint);
  }

  @override
  bool shouldRepaint(covariant _AppleLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}
