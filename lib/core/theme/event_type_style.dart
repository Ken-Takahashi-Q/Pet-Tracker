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
