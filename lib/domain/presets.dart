import '../data/local/tables.dart';

/// Presets are subcategories inside an [EventType], not new types.
/// They support English and Thai display labels and search keywords.
class Preset {
  const Preset(
    this.type,
    this.subtype,
    this.label,
    this.thaiLabel, [
    this.keywords = const [],
    this.thaiKeywords = const [],
  ]);

  final EventType type;
  final String subtype;
  final String label;
  final String thaiLabel;
  final List<String> keywords;
  final List<String> thaiKeywords;

  String displayLabel({required bool isThai}) => isThai ? thaiLabel : label;
}

const presets = <Preset>[
  // Vaccines
  Preset(
    EventType.vaccine,
    'rabies',
    'Rabies',
    'วัคซีนพิษสุนัขบ้า',
    ['shot', 'booster'],
    ['พิษสุนัขบ้า', 'วัคซีน', 'เข็มกระตุ้น'],
  ),
  Preset(
    EventType.vaccine,
    'dhpp',
    'DHPP (5-in-1)',
    'วัคซีนรวมสุนัข (DHPP)',
    ['distemper', 'parvo', 'shot'],
    ['วัคซีนรวม', 'หัด', 'ลำไส้อักเสบ'],
  ),
  Preset(
    EventType.vaccine,
    'fvrcp',
    'FVRCP (Cat 3-in-1)',
    'วัคซีนรวมแมว (FVRCP)',
    ['cat', 'shot'],
    ['วัคซีนแมว', 'ไข้หัดแมว', 'หวัดแมว'],
  ),
  Preset(
    EventType.vaccine,
    'leptospirosis',
    'Leptospirosis',
    'วัคซีนโรคฉี่หนู',
    ['lepto', 'shot'],
    ['ฉี่หนู', 'เลปโต'],
  ),

  // Vet visits
  Preset(
    EventType.vetVisit,
    'checkup',
    'Annual checkup',
    'ตรวจสุขภาพประจำปี',
    ['annual', 'exam'],
    ['ตรวจสุขภาพ', 'ประจำปี', 'หมอ'],
  ),
  Preset(
    EventType.vetVisit,
    'illness_visit',
    'Sick / urgent visit',
    'พบหมอเมื่อป่วย',
    ['sick', 'emergency', 'clinic'],
    ['ป่วย', 'ฉุกเฉิน', 'คลินิก'],
  ),
  Preset(
    EventType.vetVisit,
    'lab',
    'Blood / lab test',
    'ตรวจเลือด / แล็บ',
    ['blood', 'test', 'xray'],
    ['ตรวจเลือด', 'ผลแล็บ', 'เอกซเรย์'],
  ),
  Preset(
    EventType.vetVisit,
    'surgery',
    'Surgery / dental',
    'ผ่าตัด / ทำฟัน',
    ['operation', 'neuter', 'spay'],
    ['ผ่าตัด', 'ทำหมัน', 'ขูดหินปูน'],
  ),

  // Medication & preventives
  Preset(
    EventType.medication,
    'flea_tick',
    'Flea & tick',
    'ป้องกันเห็บหมัด',
    ['preventive', 'spot on'],
    ['เห็บ', 'หมัด', 'หยดหลัง'],
  ),
  Preset(
    EventType.medication,
    'heartworm',
    'Heartworm',
    'ป้องกันพยาธิหนอนหัวใจ',
    ['preventive'],
    ['หนอนหัวใจ', 'พยาธิ'],
  ),
  Preset(
    EventType.medication,
    'deworming',
    'Deworming',
    'ถ่ายพยาธิ',
    ['worms', 'parasite'],
    ['พยาธิ', 'ยาถ่ายพยาธิ'],
  ),
  Preset(
    EventType.medication,
    'prescription',
    'Prescription / course',
    'ยารักษา / ยาประจำ',
    ['medicine', 'antibiotic', 'dose'],
    ['ยา', 'กินยา', 'รักษา'],
  ),

  // Weight
  Preset(
    EventType.weight,
    'weigh_in',
    'Weight check',
    'ชั่งน้ำหนัก',
    ['scale'],
    ['น้ำหนัก', 'ตาชั่ง'],
  ),

  // Symptom
  Preset(
    EventType.symptom,
    'stomach',
    'Vomiting / diarrhea',
    'อาเจียน / ท้องเสีย',
    ['vomit', 'diarrhea', 'tummy'],
    ['อ้วก', 'ท้องเสีย', 'ถ่ายเหลว'],
  ),
  Preset(
    EventType.symptom,
    'skin_allergy',
    'Itching / skin rash',
    'คัน / ผื่นผิวหนัง',
    ['scratch', 'allergy', 'skin'],
    ['คัน', 'ผื่น', 'แพ้', 'ผิวหนัง'],
  ),
  Preset(
    EventType.symptom,
    'appetite',
    'Low appetite / lethargy',
    'เบื่ออาหาร / ซึม',
    ['tired', 'eating'],
    ['ไม่กินข้าว', 'ซึม', 'อ่อนเพลีย'],
  ),

  // Grooming
  Preset(
    EventType.grooming,
    'bath',
    'Bath & blow dry',
    'อาบน้ำเป่าขน',
    ['wash', 'shampoo'],
    ['อาบน้ำ', 'เป่าขน'],
  ),
  Preset(
    EventType.grooming,
    'haircut',
    'Haircut / trim',
    'ตัดขน',
    ['groomer', 'shave'],
    ['ตัดขน', 'เล็มขน'],
  ),
  Preset(
    EventType.grooming,
    'nail_trim',
    'Nail trim',
    'ตัดเล็บ',
    ['claws', 'nails'],
    ['เล็บ', 'ตัดเล็บ'],
  ),
  Preset(
    EventType.grooming,
    'ear_clean',
    'Ear cleaning',
    'เช็ดหู',
    ['ears'],
    ['หู', 'ทำความสะอาดหู'],
  ),
  Preset(
    EventType.grooming,
    'dental',
    'Teeth brushing',
    'แปรงฟัน',
    ['dental', 'teeth'],
    ['ฟัน', 'แปรงฟัน'],
  ),

  // Expenses (THB)
  Preset(
    EventType.expense,
    'food_bag',
    'Pet food & treats',
    'ค่าอาหารและขนม',
    ['kibble', 'wet food', 'snack'],
    ['อาหาร', 'อาหารเม็ด', 'ขนม'],
  ),
  Preset(
    EventType.expense,
    'vet_bill',
    'Vet & clinic bill',
    'ค่ารักษาพยาบาล',
    ['clinic', 'hospital', 'doctor'],
    ['ค่ารักษา', 'โรงพยาบาลสัตว์', 'คลินิก'],
  ),
  Preset(
    EventType.expense,
    'grooming_bill',
    'Grooming & spa',
    'ค่าอาบน้ำตัดขน',
    ['salon', 'bath'],
    ['อาบน้ำ', 'ตัดขน', 'สปา'],
  ),
  Preset(
    EventType.expense,
    'supplies_toys',
    'Litter, toys & gear',
    'ของใช้ ทรายแมว และของเล่น',
    ['litter', 'leash', 'bed', 'toy'],
    ['ทรายแมว', 'ของเล่น', 'สายจูง', 'ของใช้'],
  ),
  Preset(
    EventType.expense,
    'boarding',
    'Boarding & pet hotel',
    'ค่าฝากเลี้ยง / โรงแรมสัตว์',
    ['hotel', 'sitter'],
    ['ฝากเลี้ยง', 'โรงแรมสัตว์'],
  ),
  Preset(
    EventType.expense,
    'insurance',
    'Pet insurance',
    'ประกันสัตว์เลี้ยง',
    ['premium', 'policy'],
    ['ประกัน'],
  ),

  // Milestones
  Preset(
    EventType.milestone,
    'gotcha_day',
    'New home / Gotcha day',
    'วันแรกที่มาอยู่ด้วยกัน',
    ['adoption', 'home'],
    ['รับเลี้ยง', 'วันแรก'],
  ),
  Preset(
    EventType.milestone,
    'learned_trick',
    'Learned a new trick',
    'ทำท่าใหม่ได้แล้ว',
    ['sit', 'training'],
    ['ขอมือ', 'นั่ง', 'ฝึก'],
  ),
  Preset(
    EventType.milestone,
    'met_friend',
    'Made a new friend',
    'เจอเพื่อนใหม่',
    ['friend', 'playdate'],
    ['เพื่อนใหม่'],
  ),
  Preset(
    EventType.milestone,
    'first_trip',
    'First trip / outing',
    'เที่ยวครั้งแรก',
    ['snow', 'beach', 'park'],
    ['เที่ยว', 'ทะเล', 'สวน'],
  ),

  // Records
  Preset(
    EventType.document,
    'vaccine_book',
    'Vaccine booklet',
    'สมุดวัคซีน',
    ['book', 'certificate'],
    ['สมุดวัคซีน', 'ใบรับรอง'],
  ),
  Preset(
    EventType.document,
    'lab_report',
    'Lab / X-ray report',
    'ผลตรวจ / เอกสารแพทย์',
    ['pdf', 'report'],
    ['ผลเลือด', 'ใบตรวจ'],
  ),
  Preset(
    EventType.renewal,
    'license',
    'Pet registration / license',
    'ต่อทะเบียนสัตว์เลี้ยง',
    ['registration'],
    ['ทะเบียน'],
  ),
  Preset(
    EventType.renewal,
    'microchip',
    'Microchip renewal',
    'อัปเดตข้อมูลไมโครชิป',
    ['chip'],
    ['ไมโครชิป'],
  ),
];

/// Matches preset EN/TH labels, keywords, and type names.
List<Preset> searchPresets(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return presets;
  return presets
      .where(
        (p) =>
            p.label.toLowerCase().contains(q) ||
            p.thaiLabel.toLowerCase().contains(q) ||
            p.type.name.toLowerCase().contains(q) ||
            p.keywords.any((k) => k.toLowerCase().contains(q)) ||
            p.thaiKeywords.any((k) => k.toLowerCase().contains(q)),
      )
      .toList();
}

/// Returns the localized subcategory label for [subtype], falling back to a
/// cleaned string if no preset matches.
String presetLabelForSubtype(String subtype, {required bool isThai}) {
  final match = presets.where((p) => p.subtype == subtype).firstOrNull;
  if (match != null) return match.displayLabel(isThai: isThai);
  return subtype.replaceAll('_', ' ');
}
