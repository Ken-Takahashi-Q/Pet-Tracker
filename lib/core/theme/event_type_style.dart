import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/local/tables.dart';
import 'app_theme.dart';

/// Icon + pastel tile color for an [EventType]. Colors reuse the tiles from the
/// Add sheet so every type looks the same everywhere.
class EventTypeStyle {
  const EventTypeStyle({required this.icon, required this.tile});

  final IconData icon;
  final Color tile;
}

EventTypeStyle eventTypeStyle(EventType type) {
  return switch (type) {
    EventType.vaccine => const EventTypeStyle(
      icon: Icons.vaccines_rounded,
      tile: AppColors.tileVaccine,
    ),
    EventType.vetVisit => const EventTypeStyle(
      icon: Icons.local_hospital_rounded,
      tile: AppColors.tileVetVisit,
    ),
    EventType.medication => const EventTypeStyle(
      icon: Icons.medication_rounded,
      tile: AppColors.tileMedication,
    ),
    EventType.weight => const EventTypeStyle(
      icon: Icons.monitor_weight_rounded,
      tile: AppColors.tileWeight,
    ),
    EventType.expense => const EventTypeStyle(
      icon: Icons.payments_rounded,
      tile: AppColors.tileExpense,
    ),
    EventType.milestone => const EventTypeStyle(
      icon: Icons.auto_awesome_rounded,
      tile: AppColors.tileMilestone,
    ),
    EventType.photo => const EventTypeStyle(
      icon: Icons.photo_camera_rounded,
      tile: AppColors.tilePhoto,
    ),
    EventType.grooming => const EventTypeStyle(
      icon: Icons.content_cut_rounded,
      tile: AppColors.tileMore,
    ),
    EventType.meal => const EventTypeStyle(
      icon: Icons.restaurant_rounded,
      tile: AppColors.tileMore,
    ),
    EventType.symptom => const EventTypeStyle(
      icon: Icons.healing_rounded,
      tile: AppColors.tileMore,
    ),
    EventType.note => const EventTypeStyle(
      icon: Icons.sticky_note_2_rounded,
      tile: AppColors.tileMore,
    ),
    _ => const EventTypeStyle(
      icon: Icons.pets_rounded,
      tile: AppColors.tileMore,
    ),
  };
}

/// Renders the icon for [type], using a diagonal capsule pill vector for
/// [EventType.medication] instead of a medicine bottle icon.
class EventTypeIcon extends StatelessWidget {
  const EventTypeIcon({
    super.key,
    required this.type,
    this.size = 20,
    this.color,
  });

  final EventType type;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? IconTheme.of(context).color ?? AppColors.ink;
    if (type == EventType.medication) {
      return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _CapsuleIconPainter(color: effectiveColor),
        ),
      );
    }
    return Icon(
      eventTypeStyle(type).icon,
      size: size,
      color: effectiveColor,
    );
  }
}

class _CapsuleIconPainter extends CustomPainter {
  const _CapsuleIconPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final w = s * 0.44;
    final h = s * 0.88;
    final r = w / 2;
    final stroke = (s * 0.105).clamp(1.3, 2.5);

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-math.pi / 4);

    final outerRect = Rect.fromCenter(
      center: Offset.zero,
      width: w,
      height: h,
    );
    final outerRRect = RRect.fromRectAndRadius(outerRect, Radius.circular(r));

    // Solid top half of the capsule.
    canvas.save();
    canvas.clipRRect(outerRRect);
    canvas.drawRect(
      Rect.fromLTRB(-w, -h, w, 0),
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    canvas.restore();

    // Crisp outline around the whole capsule + center seam.
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final insetRRect = RRect.fromRectAndRadius(
      outerRect.deflate(stroke / 2),
      Radius.circular((r - stroke / 2).clamp(1.0, r)),
    );
    canvas.drawRRect(insetRRect, strokePaint);
    canvas.drawLine(
      Offset(-w / 2 + stroke / 2, 0),
      Offset(w / 2 - stroke / 2, 0),
      strokePaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CapsuleIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
