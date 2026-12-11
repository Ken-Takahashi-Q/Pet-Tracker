import '../data/local/tables.dart';

/// Presets are suggestions inside a type, not new types. They also power search.
class Preset {
  const Preset(this.type, this.subtype, this.label, [this.keywords = const []]);
  final EventType type;
  final String subtype;
  final String label;
  final List<String> keywords;
}

const presets = <Preset>[
  Preset(EventType.vaccine, 'rabies', 'Rabies', ['shot', 'booster']),
  Preset(EventType.vaccine, 'dhpp', 'DHPP', ['distemper', 'parvo', 'shot']),
  Preset(EventType.vaccine, 'fvrcp', 'FVRCP', ['cat', 'shot']),
  Preset(EventType.medication, 'flea_tick', 'Flea and tick', ['preventive']),
  Preset(EventType.medication, 'heartworm', 'Heartworm', ['preventive']),
  Preset(EventType.medication, 'deworming', 'Deworming', ['worms']),
  Preset(EventType.grooming, 'nail_trim', 'Nail trim', ['claws', 'nails']),
  Preset(EventType.grooming, 'bath', 'Bath', ['wash']),
  Preset(EventType.grooming, 'haircut', 'Haircut', ['groomer']),
  Preset(EventType.grooming, 'dental', 'Teeth cleaning', ['dental']),
  Preset(EventType.vetVisit, 'checkup', 'Checkup', ['annual']),
  Preset(EventType.vetVisit, 'surgery', 'Surgery', ['operation']),
  Preset(EventType.vetVisit, 'lab', 'Lab test', ['blood', 'test']),
  Preset(EventType.weight, 'weigh_in', 'Weight check', ['scale']),
  Preset(EventType.expense, 'insurance', 'Insurance', ['premium']),
  Preset(EventType.expense, 'food_bag', 'Food bag', ['kibble']),
  Preset(EventType.renewal, 'license', 'License', ['registration']),
  Preset(EventType.renewal, 'microchip', 'Microchip', ['chip']),
];

/// Matches preset labels, keywords, and type names.
List<Preset> searchPresets(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return presets;
  return presets
      .where(
        (p) =>
            p.label.toLowerCase().contains(q) ||
            p.type.name.toLowerCase().contains(q) ||
            p.keywords.any((k) => k.contains(q)),
      )
      .toList();
}
