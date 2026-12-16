import '../data/local/tables.dart';

/// Presets are subcategories inside an [EventType], not new types.
/// They support English and Thai display labels and search keywords.
class Preset {
  const Preset(
    this.type,
    this.subcategoryId,
    this.nameEn,
    this.nameTh, [
    this.keywords = const [],
    this.thaiKeywords = const [],
  ]);

  final EventType type;
  final String subcategoryId;
  final String nameEn;
  final String nameTh;
  final List<String> keywords;
  final List<String> thaiKeywords;

  String displayLabel({required bool isThai}) => isThai ? nameTh : nameEn;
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
  Preset(
    EventType.vaccine,
    'felv',
    'FeLV (Feline leukemia)',
    'วัคซีนลิวคีเมียแมว (FeLV)',
    ['cat', 'leukemia', 'shot'],
    ['ลิวคีเมีย', 'วัคซีนแมว'],
  ),
  Preset(
    EventType.vaccine,
    'bordetella',
    'Bordetella (Kennel cough)',
    'วัคซีนหลอดลมอักเสบ',
    ['kennel cough', 'dog', 'shot'],
    ['หลอดลมอักเสบ', 'ไอสุนัข'],
  ),
  Preset(
    EventType.vaccine,
    'fip',
    'FIP',
    'วัคซีนเยื่อบุช่องท้องอักเสบ (FIP)',
    ['cat', 'shot'],
    ['เยื่อบุช่องท้องอักเสบ', 'แมว'],
  ),
  Preset(
    EventType.vaccine,
    'booster',
    'Annual booster',
    'วัคซีนเข็มกระตุ้น',
    ['booster', 'annual', 'shot'],
    ['เข็มกระตุ้น', 'ประจำปี'],
  ),
  Preset(
    EventType.vaccine,
    'vaccine_other',
    'Other vaccine',
    'วัคซีนอื่น ๆ',
    ['other', 'shot'],
    ['อื่น ๆ', 'วัคซีน'],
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
    'Surgery',
    'ผ่าตัด',
    ['operation'],
    ['ผ่าตัด'],
  ),
  Preset(
    EventType.vetVisit,
    'dental_visit',
    'Dental / scaling',
    'ทำฟัน / ขูดหินปูน',
    ['dental', 'teeth', 'scaling'],
    ['ทำฟัน', 'ขูดหินปูน', 'ช่องปาก'],
  ),
  Preset(
    EventType.vetVisit,
    'sterilization',
    'Spay / neuter',
    'ทำหมัน',
    ['neuter', 'spay'],
    ['ทำหมัน'],
  ),
  Preset(
    EventType.vetVisit,
    'follow_up',
    'Follow-up visit',
    'นัดติดตามอาการ',
    ['recheck', 'follow up'],
    ['ติดตามอาการ', 'นัดหมอ'],
  ),
  Preset(
    EventType.vetVisit,
    'vet_other',
    'Other vet visit',
    'พบหมออื่น ๆ',
    ['other', 'clinic'],
    ['อื่น ๆ', 'พบหมอ'],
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
  Preset(
    EventType.medication,
    'supplement',
    'Vitamins / supplement',
    'วิตามิน / อาหารเสริม',
    ['vitamin', 'supplement', 'probiotic'],
    ['วิตามิน', 'อาหารเสริม', 'บำรุง'],
  ),
  Preset(
    EventType.medication,
    'ear_eye_drops',
    'Ear / eye drops',
    'ยาหยอดหู / หยอดตา',
    ['ear', 'eye', 'drops'],
    ['หยอดหู', 'หยอดตา'],
  ),
  Preset(
    EventType.medication,
    'topical',
    'Topical / ointment',
    'ยาทาภายนอก',
    ['cream', 'spray', 'skin'],
    ['ยาทา', 'สเปรย์', 'แผล'],
  ),
  Preset(
    EventType.medication,
    'med_other',
    'Other medication',
    'ยาอื่น ๆ',
    ['other', 'medicine'],
    ['อื่น ๆ', 'ยา'],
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
    'Food & treats',
    'ค่าอาหารและขนม',
    ['kibble', 'wet food', 'snack'],
    ['อาหาร', 'อาหารเม็ด', 'ขนม'],
  ),
  Preset(
    EventType.expense,
    'vet_bill',
    'Vet & medical',
    'ค่ารักษา / สัตวแพทย์',
    ['vet', 'clinic', 'hospital', 'treatment'],
    ['ค่ารักษา', 'สัตวแพทย์', 'คลินิก', 'โรงพยาบาล'],
  ),
  Preset(
    EventType.expense,
    'med_vaccine_bill',
    'Vaccine & medicine',
    'ค่ายาและวัคซีน',
    ['vaccine', 'medicine', 'preventive', 'supplement'],
    ['ค่ายา', 'วัคซีน', 'วิตามิน'],
  ),
  Preset(
    EventType.expense,
    'grooming_bill',
    'Grooming & spa',
    'อาบน้ำตัดขน',
    ['salon', 'bath'],
    ['อาบน้ำ', 'ตัดขน', 'สปา'],
  ),
  Preset(
    EventType.expense,
    'litter_pads',
    'Litter & pee pads',
    'ทรายแมว / แผ่นรองฉี่',
    ['litter', 'pee pad', 'hygiene'],
    ['ทรายแมว', 'แผ่นรองฉี่', 'ทำความสะอาด'],
  ),
  Preset(
    EventType.expense,
    'supplies_toys',
    'Supplies & toys',
    'ของใช้และของเล่น',
    ['leash', 'bed', 'toy', 'bowl', 'cage'],
    ['ของเล่น', 'สายจูง', 'ของใช้', 'ที่นอน'],
  ),
  Preset(
    EventType.expense,
    'accessories',
    'Clothes & accessories',
    'เสื้อผ้า / อุปกรณ์เสริม',
    ['collar', 'clothes', 'harness'],
    ['เสื้อผ้า', 'ปลอกคอ', 'สายรัดอก'],
  ),
  Preset(
    EventType.expense,
    'boarding',
    'Boarding & pet hotel',
    'ฝากเลี้ยง / โรงแรมสัตว์',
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
  Preset(
    EventType.expense,
    'expense_other',
    'Other expense',
    'ค่าใช้จ่ายอื่น ๆ',
    ['other', 'misc'],
    ['อื่น ๆ', 'ค่าใช้จ่าย'],
  ),

  // Milestones
  Preset(
    EventType.milestone,
    'birthday',
    'Birthday',
    'วันเกิด',
    ['bday', 'party', 'cake'],
    ['วันเกิด', 'ฉลอง'],
  ),
  Preset(
    EventType.milestone,
    'gotcha_day',
    'Adoption anniversary',
    'วันรับเลี้ยง',
    ['adoption', 'gotcha', 'anniversary'],
    ['รับเลี้ยง', 'ครบรอบ'],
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
    'trip',
    'Trip / outing',
    'ไปเที่ยว',
    ['snow', 'beach', 'park', 'travel'],
    ['เที่ยว', 'ทะเล', 'สวน'],
  ),
  Preset(
    EventType.milestone,
    'first_walk',
    'First walk',
    'เดินเล่นครั้งแรก',
    ['walk', 'park', 'first'],
    ['เดินเล่น', 'ครั้งแรก'],
  ),
  Preset(
    EventType.milestone,
    'first_bath',
    'First bath',
    'อาบน้ำครั้งแรก',
    ['bath', 'grooming', 'first'],
    ['อาบน้ำ', 'ครั้งแรก'],
  ),
  Preset(
    EventType.milestone,
    'first_vet',
    'First vet visit',
    'พบหมอครั้งแรก',
    ['vet', 'clinic', 'first'],
    ['พบหมอ', 'ครั้งแรก'],
  ),
  Preset(
    EventType.milestone,
    'cute_moment',
    'Special memory',
    'ความทรงจำพิเศษ',
    ['cute', 'memory', 'photo'],
    ['น่ารัก', 'ความทรงจำ', 'พิเศษ'],
  ),
  Preset(
    EventType.milestone,
    'milestone_other',
    'Other milestone',
    'ก้าวสำคัญอื่น ๆ',
    ['other'],
    ['อื่น ๆ', 'ก้าวสำคัญ'],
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

/// Resolves a stable subcategory ID within an optional event type.
Preset? presetForSubcategoryId(String id, {EventType? type}) {
  return presets
      .where((p) => p.subcategoryId == id && (type == null || p.type == type))
      .firstOrNull;
}

/// Matches preset EN/TH labels, keywords, and type names.
List<Preset> searchPresets(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return presets;
  return presets
      .where(
        (p) =>
            p.nameEn.toLowerCase().contains(q) ||
            p.nameTh.toLowerCase().contains(q) ||
            p.type.name.toLowerCase().contains(q) ||
            p.keywords.any((k) => k.toLowerCase().contains(q)) ||
            p.thaiKeywords.any((k) => k.toLowerCase().contains(q)),
      )
      .toList();
}

/// Resolves a localized display name from a stable subcategory ID.
String subcategoryNameForId(String subcategoryId, {required bool isThai}) {
  final match = presetForSubcategoryId(subcategoryId);
  if (match != null) return match.displayLabel(isThai: isThai);
  return subcategoryId.replaceAll('_', ' ');
}

/// Backward-compatible helper for callers not yet migrated.
@Deprecated('Use subcategoryNameForId; subtype values are stable IDs.')
String presetLabelForSubtype(String subtype, {required bool isThai}) =>
    subcategoryNameForId(subtype, isThai: isThai);
