/// Clip names must match the GLB exactly.
enum PetClip { idle, eat, drink, sleep, happy, walk, weigh, medicine }

extension PetClipX on PetClip {
  bool get loops =>
      this == PetClip.idle || this == PetClip.sleep || this == PetClip.walk;
}

/// Event type id -> clip. Adjust ids to your 18 event types.
PetClip clipForEvent(String eventType) => switch (eventType) {
  'food' || 'meal' => PetClip.eat,
  'water' => PetClip.drink,
  'weight' => PetClip.weigh,
  'medication' => PetClip.medicine,
  _ => PetClip.happy,
};
