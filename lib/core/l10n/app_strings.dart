import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/tables.dart';
import '../../domain/meal.dart';
import '../theme/theme_provider.dart';

/// Reactive localization strings provider backed by [languageProvider].
final stringsProvider = Provider<AppStrings>((ref) {
  return AppStrings.of(ref.watch(languageProvider));
});

/// Centralized English & Thai strings for all active screens.
class AppStrings {
  const AppStrings._(this.isThai);

  factory AppStrings.of(AppLanguage lang) => AppStrings._(lang == AppLanguage.th);

  final bool isThai;

  // Navigation & Top bar
  String get navToday => isThai ? 'วันนี้' : 'Today';
  String get navTimeline => isThai ? 'ไทม์ไลน์' : 'Timeline';
  String get navCosts => isThai ? 'ค่าใช้จ่าย' : 'Costs';
  String get navPets => isThai ? 'สัตว์เลี้ยง' : 'Pets';
  String get homeChip => isThai ? 'บ้าน ▾' : 'Home ▾';
  String get households => isThai ? 'ครอบครัว' : 'Households';
  String get myHousehold => isThai ? 'บ้านของฉัน' : 'My household';
  String get localJournalSubtitle =>
      isThai ? 'บันทึกรายวันแบบออฟไลน์' : 'Local-first journal';
  String get allPets => isThai ? 'ทุกตัว' : 'All pets';
  String get undo => isThai ? 'เลิกทำ' : 'Undo';
  String get close => isThai ? 'ปิด' : 'Close';
  String get save => isThai ? 'บันทึก' : 'Save';
  String get cancel => isThai ? 'ยกเลิก' : 'Cancel';
  String get delete => isThai ? 'ลบ' : 'Delete';
  String get edit => isThai ? 'แก้ไข' : 'Edit';
  String get add => isThai ? 'เพิ่ม' : 'Add';

  // Settings
  String get settings => isThai ? 'ตั้งค่า' : 'Settings';
  String get language => isThai ? 'ภาษา' : 'Language';
  String get languageSubtitle =>
      isThai ? 'เลือกภาษาอังกฤษหรือภาษาไทย' : 'Choose English or Thai';
  String get appearance => isThai ? 'ธีม' : 'Appearance';
  String get appearanceSubtitle => isThai
      ? 'เลือกระบบ สว่าง หรือมืด'
      : 'Choose System, Light, or Dark theme';
  String get themeSystem => isThai ? 'ระบบ' : 'System';
  String get themeLight => isThai ? 'สว่าง' : 'Light';
  String get themeDark => isThai ? 'มืด' : 'Dark';
  String get units => isThai ? 'หน่วยวัด' : 'Units';
  String get unitsSubtitle => isThai
      ? 'หน่วยน้ำหนักเริ่มต้นสำหรับบันทึกและโปรไฟล์'
      : 'Default weight unit across logging and profiles';
  String get unitKg => isThai ? 'กิโลกรัม (kg)' : 'Kilograms (kg)';
  String get unitLb => isThai ? 'ปอนด์ (lb)' : 'Pounds (lb)';
  String get notifications => isThai ? 'การแจ้งเตือน' : 'Notifications';
  String get notificationsSubtitle => isThai
      ? 'เวลาเตือนเริ่มต้น แจ้งเตือนล่วงหน้า ช่วงเงียบ'
      : 'Default reminder time, lead times, quiet hours';
  String get householdsSubtitle => isThai
      ? 'จัดการสมาชิก คำเชิญ และการดูแลร่วมกัน'
      : 'Manage members, invites, and shared care';
  String get dataExport => isThai ? 'ข้อมูลและการส่งออก' : 'Data & export';
  String get dataExportSubtitle => isThai
      ? 'ส่งออก JSON / CSV สถานะสำรองข้อมูล ลบบัญชี'
      : 'Export JSON / CSV, backup status, delete account';
  String get subscription => isThai ? 'สมาชิกพรีเมียม' : 'Subscription';
  String get subscriptionSubtitle => isThai
      ? 'ซิงค์หลายตัว แชร์ในบ้าน สำรองข้อมูลบนคลาวด์'
      : 'Multi-pet sync, household sharing, cloud backup';

  // Today screen
  String greeting(int hour) {
    if (isThai) {
      if (hour < 12) return 'สวัสดีตอนเช้า';
      if (hour < 17) return 'สวัสดีตอนบ่าย';
      return 'สวัสดีตอนเย็น';
    }
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String get addFirstPetSubtitle => isThai
      ? 'เพิ่มสัตว์เลี้ยงตัวแรกเพื่อเริ่มบันทึกการดูแล'
      : 'Add a pet to begin your care journal';
  String get everythingLooksGood =>
      isThai ? 'วันนี้ทุกอย่างเรียบร้อยดี' : 'Everything looks good today';
  String comingUpCountSubtitle(int count) => isThai
      ? 'มี $count รายการที่กำลังจะถึง'
      : '$count care ${count == 1 ? 'reminder' : 'reminders'} coming up';
  String get meetYourFirstPet =>
      isThai ? 'เพิ่มสัตว์เลี้ยงตัวแรก' : 'Meet your first pet';
  String get onboardingBlurb => isThai
      ? 'บันทึกอาหาร เดินเล่น น้ำหนัก วัคซีน และความทรงจำดีๆ ในที่เดียว'
      : 'Track meals, walks, weight, vaccines, and favorite memories in one calm place.';
  String get addYourFirstPet =>
      isThai ? 'เพิ่มสัตว์เลี้ยงตัวแรก' : 'Add your first pet';
  String get readyForToday => isThai ? 'พร้อมสำหรับวันนี้' : 'Ready for today';
  String loggedToday(int count) =>
      isThai ? 'บันทึกแล้ว $count' : '$count logged today';
  String foodPortionFor(String petName) => isThai
      ? 'ปริมาณอาหารของ $petName'
      : 'Food portion, saved for $petName';
  String get noMealYet => isThai ? 'ยังไม่ได้ให้อาหาร' : 'No meal yet';
  String get tapToLog => isThai ? 'แตะเพื่อบันทึก' : 'Tap to log';
  String fedAt(String time) => isThai ? 'ให้แล้ว $time ✓' : 'Fed $time ✓';
  String fedSlotButton(MealSlot slot) => isThai
      ? 'ให้${mealSlotLabel(slot)}แล้ว'
      : 'Fed ${mealSlotLabel(slot).toLowerCase()}';
  String get mealsLabel => isThai ? 'มื้ออาหาร' : 'Meals';
  String get walk => isThai ? 'เดินเล่น' : 'Walk';
  String get water => isThai ? 'ดื่มน้ำ' : 'Drink water';
  String get treats => isThai ? 'ขนม' : 'Treats';
  String get weight => isThai ? 'น้ำหนัก' : 'Weight';
  String get comingUp => isThai ? 'รายการที่กำลังจะถึง' : 'Coming up';
  String get allCaughtUp =>
      isThai ? 'เรียบร้อยครบหมดแล้ว' : 'All caught up for now';
  String get skip => isThai ? 'ข้าม' : 'Skip';
  String get snooze => isThai ? 'เลื่อน' : 'Snooze';
  String snoozeTitle(String title) =>
      isThai ? 'เลื่อน "$title"' : 'Snooze "$title"';
  String get snooze1Hour => isThai ? 'อีก 1 ชั่วโมง' : 'In 1 hour';
  String get snoozeTonight => isThai ? 'คืนนี้ (20:00 น.)' : 'Tonight (8:00 pm)';
  String get snoozeTomorrow => isThai ? 'พรุ่งนี้เช้า' : 'Tomorrow morning';
  String get snoozeNextWeek => isThai ? 'สัปดาห์หน้า' : 'Next week';
  String loggedForPet(String item, String petName) =>
      isThai ? 'บันทึก $item ให้ $petName แล้ว' : '$item logged for $petName';
  String clearedItemForPet(String item, String petName) =>
      isThai ? 'ยกเลิก$itemของ $petName แล้ว' : 'Cleared $item for $petName';
  String revertedWater(String petName) =>
      isThai ? 'ยกเลิกน้ำดื่มของ $petName แล้ว' : 'Cleared water for $petName';
  String removedOneForPet(String item, String petName) => isThai
      ? 'ลด $item ของ $petName ลง 1 แล้ว'
      : 'Removed 1 $item for $petName';
  String completedForPet(String title, String petName) => isThai
      ? 'ทำ "$title" ให้ $petName เรียบร้อย'
      : 'Completed $title for $petName';
  String skippedForPet(String title, String petName) =>
      isThai ? 'ข้าม "$title" ของ $petName แล้ว' : 'Skipped $title for $petName';
  String snoozedMessage(String title) =>
      isThai ? 'เลื่อน "$title" แล้ว' : 'Snoozed "$title"';

  // Meal & Weight sheets
  String get logAMeal => isThai ? 'บันทึกมื้ออาหาร' : 'Log a meal';
  String portionFor(String petName) =>
      isThai ? 'ปริมาณของ $petName' : 'Portion for $petName';
  String get savedForNextTime =>
      isThai ? 'จำไว้ใช้ครั้งถัดไป' : 'Saved for next time';
  String get markAsFed => isThai ? 'บันทึกว่าให้อาหารแล้ว' : 'Mark as fed';
  String logWeightFor(String petName) =>
      isThai ? 'บันทึกน้ำหนักของ $petName' : 'Log weight for $petName';
  String get saveWeight => isThai ? 'บันทึกน้ำหนัก' : 'Save weight';
  String get enterValidWeight =>
      isThai ? 'กรุณากรอกน้ำหนักที่ถูกต้อง' : 'Enter a valid weight';

  // Sizes & Meal slots
  String sizeLabel(String size) => switch (size) {
        'small' => isThai ? 'เล็ก' : 'Small',
        'large' => isThai ? 'ใหญ่' : 'Large',
        _ => isThai ? 'กลาง' : 'Medium',
      };

  String gramsHint(String size) => switch (size) {
        'small' => isThai ? 'ประมาณ 60 กรัม' : 'about 60 g',
        'large' => isThai ? 'ประมาณ 180 กรัม' : 'about 180 g',
        _ => isThai ? 'ประมาณ 120 กรัม' : 'about 120 g',
      };

  String mealSlotLabel(MealSlot slot) => switch (slot) {
        MealSlot.breakfast => isThai ? 'มื้อเช้า' : 'Breakfast',
        MealSlot.lunch => isThai ? 'มื้อกลางวัน' : 'Lunch',
        MealSlot.dinner => isThai ? 'มื้อเย็น' : 'Dinner',
        MealSlot.snack => isThai ? 'ของว่าง' : 'Snack',
      };

  String relativeDueLabel(DateTime due) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(due.year, due.month, due.day);
    final diff = dueDay.difference(today).inDays;
    if (isThai) {
      if (diff < 0) return 'เลยกำหนด';
      if (diff == 0) return 'วันนี้';
      if (diff == 1) return 'พรุ่งนี้';
      return 'อีก $diff วัน';
    }
    if (diff < 0) return 'overdue';
    if (diff == 0) return 'today';
    if (diff == 1) return 'tomorrow';
    return 'in $diff days';
  }

  // Timeline
  String storyTitle(String? petName) => petName != null
      ? (isThai ? 'เรื่องราวของ $petName' : "$petName's story")
      : (isThai ? 'เรื่องราวของน้องๆ' : "Our pets' story");
  String get searchTimelineHint =>
      isThai ? 'ค้นหาไทม์ไลน์...' : 'Search timeline...';
  String get timelineStartsHere =>
      isThai ? 'ไทม์ไลน์ของคุณเริ่มที่นี่' : 'Your timeline starts here';
  String get addFirstEvent =>
      isThai ? 'เพิ่มเหตุการณ์แรก' : 'Add first event';
  String get noMatchingMoments =>
      isThai ? 'ไม่พบรายการที่ตรงกัน' : 'No matching moments found';
  String get clearFilters => isThai ? 'ล้างตัวกรอง' : 'Clear filters';
  String get milestoneBadge => isThai ? 'ความทรงจำสำคัญ' : 'Milestone';
  String get everyMomentInOnePlace =>
      isThai ? 'ทุกช่วงเวลาในที่เดียว' : 'Every moment in one place';
  String momentsCount(int count) => isThai
      ? 'บันทึกแล้ว $count รายการ'
      : '$count logged ${count == 1 ? 'moment' : 'moments'}';
  String daysTogether(int days, int count) => isThai
      ? 'อยู่ด้วยกันมา $days วัน • $count รายการ'
      : '$days days together • $count moments';
  String get categoryAll => isThai ? 'ทั้งหมด' : 'All';

  String categoryLabel(EventCategory category) => switch (category) {
        EventCategory.dailyCare => isThai ? 'ดูแลรายวัน' : 'Daily care',
        EventCategory.health => isThai ? 'สุขภาพ' : 'Health',
        EventCategory.money => isThai ? 'ค่าใช้จ่าย' : 'Money',
        EventCategory.memories => isThai ? 'ความทรงจำ' : 'Memories',
        EventCategory.records => isThai ? 'เอกสาร' : 'Records',
      };

  String eventTypeLabel(EventType type) => switch (type) {
        EventType.meal => isThai ? 'อาหาร' : 'Meal',
        EventType.water => isThai ? 'น้ำดื่ม' : 'Water',
        EventType.walk => isThai ? 'เดินเล่น' : 'Walk',
        EventType.treat => isThai ? 'ขนม' : 'Treat',
        EventType.potty => isThai ? 'ขับถ่าย' : 'Potty',
        EventType.vaccine => isThai ? 'วัคซีน' : 'Vaccine',
        EventType.vetVisit => isThai ? 'พบสัตวแพทย์' : 'Vet visit',
        EventType.medication => isThai ? 'ยา/ป้องกัน' : 'Medication',
        EventType.weight => isThai ? 'น้ำหนัก' : 'Weight',
        EventType.symptom => isThai ? 'อาการ' : 'Symptom',
        EventType.grooming => isThai ? 'อาบน้ำตัดขน' : 'Grooming',
        EventType.expense => isThai ? 'ค่าใช้จ่าย' : 'Expense',
        EventType.milestone => isThai ? 'ก้าวสำคัญ' : 'Milestone',
        EventType.photo => isThai ? 'รูปภาพ' : 'Photo',
        EventType.note => isThai ? 'บันทึก' : 'Note',
        EventType.trip => isThai ? 'ท่องเที่ยว' : 'Trip',
        EventType.document => isThai ? 'เอกสาร' : 'Document',
        EventType.renewal => isThai ? 'ต่ออายุ' : 'Renewal',
      };

  // Costs
  String get thisMonth => isThai ? 'เดือนนี้' : 'This month';
  String get allTime => isThai ? 'ทั้งหมด' : 'All time';
  String get noExpensesYet =>
      isThai ? 'ยังไม่มีรายการค่าใช้จ่าย' : 'No expenses logged yet';
  String get logExpense => isThai ? 'บันทึกค่าใช้จ่าย' : 'Log expense';
  String get recentExpenses =>
      isThai ? 'ค่าใช้จ่ายล่าสุด' : 'RECENT EXPENSES';

  // Pets & Create Pet
  String get yourPets => isThai ? 'สัตว์เลี้ยงของคุณ' : 'Your pets';
  String get addPet => isThai ? 'เพิ่มสัตว์เลี้ยง' : 'Add pet';
  String get addFirstPetEmpty => isThai
      ? 'เพิ่มสัตว์เลี้ยงตัวแรกเพื่อเริ่มบันทึกเรื่องราว'
      : 'Add your first pet to start keeping their story';
  String get allUpToDate => isThai ? 'อัปเดตครบแล้ว' : 'All up to date';
  String get meetYourPet => isThai ? 'ทำความรู้จักสัตว์เลี้ยง' : 'Meet your pet';
  String get photoPickerSoon => isThai
      ? 'ตัวเลือกรูปภาพจะเพิ่มเร็วๆ นี้'
      : 'Photo library picker coming soon';
  String get nameLabel => isThai ? 'ชื่อ' : 'Name';
  String get speciesLabel => isThai ? 'ชนิดสัตว์' : 'Species';
  String get birthdayLabel => isThai ? 'วันเกิด' : 'Birthday';
  String get selectBirthdayHint => isThai
      ? 'เลือกวันเกิดหรือวันที่รับเลี้ยง'
      : 'Select birthday or adoption date';
  String get approxAgeToggle => isThai
      ? 'ไม่แน่ใจ? ใช้อายุโดยประมาณแทน'
      : 'Not sure? Use an approximate age instead';
  String get hideApproxAge =>
      isThai ? 'ซ่อนอายุโดยประมาณ' : 'Hide approximate age';
  String get sizeLabelTitle => isThai ? 'ขนาดตัว' : 'Size';
  String get suggestedCareTitle =>
      isThai ? 'เพิ่มตารางดูแลแนะนำ' : 'Add suggested care schedule';
  String get suggestedCareSubtitle => isThai
      ? 'วัคซีนและการป้องกัน กรุณาปรึกษาสัตวแพทย์'
      : 'Vaccines and preventives. Check with your vet.';
  String savePetCta(String name) => name.isEmpty
      ? (isThai ? 'บันทึกสัตว์เลี้ยง' : 'Save pet')
      : (isThai ? 'บันทึก $name' : 'Save $name');
  String welcomeHome(String name) =>
      isThai ? 'ยินดีต้อนรับกลับบ้าน, $name' : 'Welcome home, $name';
  String get timelineStartsToday =>
      isThai ? 'ไทม์ไลน์ของคุณเริ่มตั้งแต่วันนี้' : 'Your timeline starts today.';
  String get goToToday => isThai ? 'ไปที่หน้าวันนี้' : 'Go to Today';

  String speciesName(String code) => switch (code.toLowerCase()) {
        'dog' => isThai ? 'สุนัข' : 'Dog',
        'cat' => isThai ? 'แมว' : 'Cat',
        'rabbit' => isThai ? 'กระต่าย' : 'Rabbit',
        'bird' => isThai ? 'นก' : 'Bird',
        'other' => isThai ? 'อื่นๆ' : 'Other',
        _ => code,
      };

  // Add Event / More Types / Reminders
  String get whatHappened => isThai ? 'มีอะไรเกิดขึ้น?' : 'What happened?';
  String get more => isThai ? 'เพิ่มเติม' : 'More';
  String get addEventSheetFoot => isThai
      ? 'อาหาร เดินเล่น และน้ำดื่ม บันทึกได้ในคลิกเดียวที่หน้าวันนี้'
      : 'Meals, walks and water are one tap on Today. Details are optional.';
  String get addSomething => isThai ? 'เพิ่มรายการ' : 'Add something';
  String get searchMoreHint => isThai
      ? 'ค้นหา เช่น ตัดเล็บ หรือ ประกัน'
      : 'Search, like nail trim or insurance';
  String get popular => isThai ? 'ยอดนิยม' : 'POPULAR';
  String get results => isThai ? 'ผลลัพธ์' : 'RESULTS';
  String get eventSavedSnack =>
      isThai ? 'บันทึกเหตุการณ์ลงไทม์ไลน์แล้ว' : 'Event saved to timeline';
  String get remindersTitle => isThai ? 'การแจ้งเตือน' : 'Reminders';
  String get newReminder => isThai ? 'สร้างการแจ้งเตือน' : 'New reminder';
  String get saveReminder => isThai ? 'บันทึกการแจ้งเตือน' : 'Save reminder';
  String get addForDay => isThai ? 'เพิ่มวันนี้' : 'Add for day';
  String get allUpcoming => isThai ? 'ทั้งหมดที่กำลังจะถึง' : 'ALL UPCOMING';
}
