import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/tables.dart';
import '../../domain/household_sharing.dart';
import '../../domain/meal.dart';
import '../theme/theme_provider.dart';

/// Reactive localization strings provider backed by [languageProvider].
final stringsProvider = Provider<AppStrings>((ref) {
  return AppStrings.of(ref.watch(languageProvider));
});

/// Centralized English & Thai strings for all active screens.
class AppStrings {
  const AppStrings._(this.isThai);

  factory AppStrings.of(AppLanguage lang) =>
      AppStrings._(lang == AppLanguage.th);

  final bool isThai;

  // Navigation & Top bar
  String get navToday => isThai ? 'วันนี้' : 'Today';
  String get navTimeline => isThai ? 'ไทม์ไลน์' : 'Timeline';
  String get navCosts => isThai ? 'ค่าใช้จ่าย' : 'Costs';
  String get navPets => isThai ? 'สัตว์เลี้ยง' : 'Pets';
  String get homeChip => isThai ? 'บ้าน ▾' : 'My Home ▾';
  String get households => isThai ? 'บ้าน' : 'Households';
  String get myHousehold => isThai ? 'บ้าน' : 'My Home';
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
  String get appearance => isThai ? 'ธีม' : 'Appearance';
  String get themeSystem => isThai ? 'ระบบ' : 'System';
  String get themeLight => isThai ? 'สว่าง' : 'Light';
  String get themeDark => isThai ? 'มืด' : 'Dark';
  String get units => isThai ? 'หน่วยวัด' : 'Units';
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
      ? 'เพิ่มสัตว์เลี้ยงเพื่อเริ่มบันทึกการดูแล'
      : 'Add a pet to begin your care journal';
  String get everythingLooksGood =>
      isThai ? 'วันนี้ทุกอย่างเรียบร้อยดี' : 'Everything looks good today';
  String comingUpCountSubtitle(int count) => isThai
      ? 'มี $count รายการที่กำลังจะถึงใน 30 วัน'
      : '$count care ${count == 1 ? 'reminder' : 'reminders'} in the next 30 days';
  String get meetYourFirstPet => isThai ? 'เพิ่มสัตว์เลี้ยง' : 'Meet your pet';
  String get onboardingBlurb => isThai
      ? 'บันทึกอาหาร เดินเล่น น้ำหนัก วัคซีน และความทรงจำดี ๆ ในที่เดียว'
      : 'Track meals, walks, weight, vaccines, and favorite memories in one calm place.';
  String get addYourFirstPet => isThai ? 'เพิ่มสัตว์เลี้ยง' : 'Add your pet';
  String get readyForToday => isThai ? 'พร้อมสำหรับวันนี้' : 'Ready for today';
  String foodPortionFor(String petName) =>
      isThai ? 'ปริมาณอาหารของ $petName' : 'Food portion, saved for $petName';
  String get noMealYet => isThai ? 'ยังไม่ได้ให้อาหาร' : 'No meal yet';
  String get tapToLog => isThai ? 'แตะเพื่อบันทึก' : 'Tap to log';
  String fedAt(String time) => isThai ? 'ให้แล้ว $time ✓' : 'Fed $time ✓';
  String fedSlotButton(MealSlot slot) => isThai
      ? 'ให้${mealSlotLabel(slot)}แล้ว'
      : 'Fed ${mealSlotLabel(slot).toLowerCase()}';
  String get walk => isThai ? 'เดินเล่น' : 'Walk';
  String get water => isThai ? 'ดื่มน้ำ' : 'Drink water';
  String get treats => isThai ? 'ขนม' : 'Treats';
  String get weight => isThai ? 'น้ำหนัก' : 'Weight';
  String get comingUp => isThai ? 'รายการที่กำลังจะถึง' : 'Coming up';
  String get allCaughtUp =>
      isThai ? 'เรียบร้อยหมดแล้ว' : 'All caught up for now';
  String get skip => isThai ? 'ข้าม' : 'Skip';
  String get snooze => isThai ? 'เลื่อน' : 'Snooze';
  String snoozeTitle(String title) =>
      isThai ? 'เลื่อน "$title"' : 'Snooze "$title"';
  String get snooze1Hour => isThai ? 'อีก 1 ชั่วโมง' : 'In 1 hour';
  String get snoozeTonight =>
      isThai ? 'คืนนี้ (20:00 น.)' : 'Tonight (8:00 pm)';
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
  String skippedForPet(String title, String petName) => isThai
      ? 'ข้าม "$title" ของ $petName แล้ว'
      : 'Skipped $title for $petName';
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

  String relativeDueLabel(DateTime due, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    if (due.isBefore(reference)) {
      return isThai ? 'เลยกำหนด' : 'Overdue';
    }
    final today = DateTime(reference.year, reference.month, reference.day);
    final dueDay = DateTime(due.year, due.month, due.day);
    final diff = dueDay.difference(today).inDays;
    if (isThai) {
      if (diff == 0) return 'วันนี้';
      if (diff == 1) return 'พรุ่งนี้';
      return 'อีก $diff วัน';
    }
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    return 'In $diff days';
  }

  // Timeline
  String storyTitle(String? petName) => petName != null
      ? (isThai ? 'เรื่องราวของ$petName' : "$petName's story")
      : (isThai ? 'เรื่องราวของน้องๆ' : "Our pets' story");
  String get searchTimelineHint =>
      isThai ? 'ค้นหาไทม์ไลน์...' : 'Search timeline...';
  String get timelineStartsHere =>
      isThai ? 'ไทม์ไลน์ของคุณเริ่มที่นี่' : 'Your timeline starts here';
  String get addFirstEvent => isThai ? 'เพิ่มเหตุการณ์แรก' : 'Add first event';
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
    EventType.vetVisit => isThai ? 'สัตวแพทย์' : 'Vet visit',
    EventType.medication => isThai ? 'ยา' : 'Medication',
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
  String get recentExpenses => isThai ? 'ค่าใช้จ่ายล่าสุด' : 'RECENT EXPENSES';

  // Pets & Create Pet
  String get yourPets => isThai ? 'สัตว์เลี้ยงของคุณ' : 'Your pets';
  String get addPet => isThai ? 'เพิ่มสัตว์เลี้ยง' : 'Add pet';
  String get addFirstPetEmpty => isThai
      ? 'เพิ่มสัตว์เลี้ยงเพื่อเริ่มบันทึกเรื่องราว'
      : 'Add your pet to start keeping their story';
  String get allUpToDate => isThai ? 'อัปเดตครบแล้ว' : 'All up to date';
  String get meetYourPet => isThai ? 'เพิ่มสัตว์เลี้ยง' : 'Add pet';
  String get nameLabel => isThai ? 'ชื่อ' : 'Name';
  String get speciesLabel => isThai ? 'ชนิดสัตว์' : 'Species';
  String get birthdayLabel => isThai ? 'วันเกิด' : 'Birthday';
  String get adoptionDateLabel => isThai ? 'วันที่รับเลี้ยง' : 'Adoption date';
  String get breedLabel => isThai ? 'สายพันธุ์' : 'Breed';
  String get breedNotListed =>
      isThai ? 'ไม่พบสายพันธุ์ของสัตว์เลี้ยง?' : 'Can’t find your pet’s breed?';
  String get breedOther => isThai ? 'อื่น ๆ' : 'Other';
  String get mixedBreed => isThai ? 'พันธุ์ผสม' : 'Mixed breed';
  String get optionalLabel => isThai ? 'ไม่บังคับ' : 'Optional';
  String get enterPetNameWarning =>
      isThai ? 'กรุณากรอกชื่อสัตว์เลี้ยง' : 'Please enter your pet’s name';
  String get enterSpeciesWarning =>
      isThai ? 'กรุณากรอกชนิดสัตว์' : 'Please enter a species';
  String get adoptionBeforeBirthdayWarning => isThai
      ? 'วันที่รับเลี้ยงต้องไม่ก่อนวันเกิด'
      : 'Adoption date cannot be earlier than birthday';
  String get enterTitleWarning =>
      isThai ? 'กรุณากรอกหัวข้อ' : 'Please enter a title';
  String get enterValidAmountWarning =>
      isThai ? 'กรุณากรอกจำนวนเงินที่ถูกต้อง' : 'Please enter a valid amount';
  String get sizeLabelTitle => isThai ? 'ขนาดตัว' : 'Size';
  String savePetCta(String name) => name.isEmpty
      ? (isThai ? 'บันทึกสัตว์เลี้ยง' : 'Save pet')
      : (isThai ? 'บันทึก $name' : 'Save $name');
  String welcomeHome(String name) =>
      isThai ? 'ยินดีต้อนรับกลับบ้าน, $name' : 'Welcome home, $name';
  String get goToToday => isThai ? 'ไปที่หน้าวันนี้' : 'Go to Today';

  String speciesName(String code) => switch (code.toLowerCase()) {
    'dog' => isThai ? 'สุนัข' : 'Dog',
    'cat' => isThai ? 'แมว' : 'Cat',
    'rabbit' => isThai ? 'กระต่าย' : 'Rabbit',
    'bird' => isThai ? 'นก' : 'Bird',
    'hamster' => isThai ? 'แฮมสเตอร์' : 'Hamster',
    'fish' => isThai ? 'ปลา' : 'Fish',
    'other' => isThai ? 'อื่น ๆ' : 'Other',
    _ => code,
  };

  // Add Event / More Types / Reminders
  String get whatHappened => isThai ? 'เพิ่มกิจกรรม' : 'Add activity';
  String get more => isThai ? 'เพิ่มเติม' : 'More';
  String get addSomething => isThai ? 'เพิ่มรายการ' : 'Add something';
  String get searchMoreHint => isThai
      ? 'ค้นหา เช่น ตัดเล็บ หรือ ประกัน'
      : 'Search, like nail trim or insurance';
  String get popular => isThai ? 'ยอดนิยม' : 'POPULAR';
  String get results => isThai ? 'ผลลัพธ์' : 'RESULTS';
  String get eventSavedSnack =>
      isThai ? 'บันทึกเหตุการณ์ลงไทม์ไลน์แล้ว' : 'Event saved to timeline';
  String get remindersTitle => isThai ? 'ปฏิทินแจ้งเตือน' : 'Reminders';
  String get newReminder => isThai ? 'สร้างการแจ้งเตือน' : 'New reminder';
  String get saveReminder => isThai ? 'บันทึกการแจ้งเตือน' : 'Save reminder';
  String get addForDay => isThai ? 'เพิ่ม' : 'Add';
  String get allUpcoming => isThai ? 'ทั้งหมดที่กำลังจะถึง' : 'ALL UPCOMING';

  // Notifications, Export, and Photo Picker
  String get enableNotifications =>
      isThai ? 'อนุญาตการแจ้งเตือน' : 'Enable notifications';
  String get sendTestNotification =>
      isThai ? 'ส่งการแจ้งเตือนทดสอบ' : 'Send test notification';
  String get notificationsSheetNote => isThai
      ? 'ระบบจะตั้งเวลาแจ้งเตือนล่วงหน้าสูงสุด 50 รายการ และอัปเดตทุกครั้งที่เปิดแอป ลองทดสอบขณะเปิดโหมดประหยัดแบตเตอรี่บนเครื่องจริงด้วย'
      : 'Schedules up to the next 50 upcoming reminders and refreshes each time the app opens. Test on a real phone with battery saver enabled.';
  String get notificationPermissionGranted => isThai
      ? 'เปิดสิทธิ์การแจ้งเตือนแล้ว'
      : 'Notification permissions updated';
  String get testNotificationTitle =>
      isThai ? 'แจ้งเตือนการดูแลสัตว์เลี้ยง' : 'Pet care reminder test';
  String get testNotificationBody => isThai
      ? 'การแจ้งเตือนบนอุปกรณ์ทำงานปกติ'
      : 'Local reminders are working on this device.';
  String get testNotificationSent =>
      isThai ? 'ส่งการแจ้งเตือนทดสอบแล้ว' : 'Test notification sent';
  String get shareJsonBackup =>
      isThai ? 'บันทึก / แชร์ไฟล์ JSON' : 'Save or share JSON file';
  String get copyJsonClipboard =>
      isThai ? 'คัดลอก JSON ไปยังคลิปบอร์ด' : 'Copy JSON to clipboard';
  String get jsonCopied =>
      isThai ? 'คัดลอกข้อมูล JSON แล้ว' : 'JSON backup copied to clipboard';
  String get jsonExportNote => isThai
      ? 'ส่งออกข้อมูลบ้าน สัตว์เลี้ยง เหตุการณ์ และการแจ้งเตือนทั้งหมดในเครื่องฟรี'
      : 'Free backup of all local households, pets, events, and reminders.';
  String get addPhoto => isThai ? 'เลือกรูปภาพ' : 'Choose photo';
  String get changePhoto => isThai ? 'เปลี่ยนรูปภาพ' : 'Change photo';
  String get removePhoto => isThai ? 'ลบรูปภาพ' : 'Remove photo';

  // Account & Sign-In (Google & Email)
  String get accountTitle => isThai ? 'บัญชีผู้ใช้' : 'Account';
  String get signInPromptTitle => isThai ? 'เข้าสู่ระบบ' : 'Sign in';
  String get signInPromptSubtitle => isThai
      ? 'จำเป็นต้องเข้าสู่ระบบเพื่อใช้งานแอปและสำรองข้อมูล'
      : 'Sign in required to access your pets and journal';
  String get continueWithGoogle =>
      isThai ? 'ดำเนินการต่อด้วย Google' : 'Continue with Google';
  String get continueWithApple =>
      isThai ? 'ดำเนินการต่อด้วย Apple' : 'Continue with Apple';
  String get signInBlurb => isThai
      ? 'เข้าสู่ระบบเพื่อใช้งานบันทึกการดูแลสัตว์เลี้ยง'
      : 'Sign in to access your pet care journal.';
  String get emailLabel => isThai ? 'อีเมล' : 'Email';
  String get emailHint => 'you@example.com';
  String get passwordLabel => isThai ? 'รหัสผ่าน' : 'Password';
  String get passwordHint => isThai ? 'กรอกรหัสผ่าน' : 'Enter password';
  String get forgotPassword => isThai ? 'ลืมรหัสผ่าน?' : 'Forgot password?';
  String get resetPasswordTitle => isThai ? 'รีเซ็ตรหัสผ่าน' : 'Reset password';
  String get resetPasswordSubtitle => isThai
      ? 'กรอกอีเมลที่ใช้สมัครสมาชิก เราจะส่งลิงก์สำหรับตั้งรหัสผ่านใหม่ให้คุณ'
      : 'Enter the email address linked to your account and we’ll send you a link to reset your password.';
  String get sendResetLink =>
      isThai ? 'ส่งลิงก์รีเซ็ตรหัสผ่าน' : 'Send reset link';
  String get resetEmailSentTitle =>
      isThai ? 'ตรวจสอบอีเมลของคุณ' : 'Check your email';
  String get resetEmailSentBody => isThai
      ? 'หากอีเมลนี้มีบัญชีอยู่ ระบบจะส่งลิงก์รีเซ็ตรหัสผ่านไปให้ กรุณาตรวจสอบกล่องข้อความ'
      : 'If an account exists for this email, a password reset link will be sent. Please check your inbox.';
  String get checkSpamFolder => isThai
      ? 'หากไม่พบอีเมล กรุณาตรวจสอบ Spam หรือ Junk'
      : 'If you don’t see the email, check your Spam or Junk folder.';
  String get resendResetEmail => isThai ? 'ส่งอีเมลอีกครั้ง' : 'Resend email';
  String resendResetEmailIn(int seconds) => isThai
      ? 'ส่งอีกครั้งได้ใน $seconds วินาที'
      : 'Resend in $seconds seconds';
  String get backToSignIn => isThai ? 'กลับไปเข้าสู่ระบบ' : 'Back to sign in';
  String get signInWithEmail =>
      isThai ? 'เข้าสู่ระบบด้วยอีเมล' : 'Sign in with Email';
  String get useEmailToRegister =>
      isThai ? 'เข้าสู่ระบบด้วยอีเมล' : 'Sign in with Email';
  String get emailSignInTitle =>
      isThai ? 'เข้าสู่ระบบด้วยอีเมล' : 'Sign in with email';
  String get orDivider => isThai ? 'หรือ' : 'or';
  String get signedInWithGoogle =>
      isThai ? 'เชื่อมต่อด้วย Google แล้ว' : 'Signed in with Google';
  String get signedInWithApple =>
      isThai ? 'เชื่อมต่อด้วย Apple แล้ว' : 'Signed in with Apple';
  String get signedInWithEmail =>
      isThai ? 'เข้าสู่ระบบด้วยอีเมลแล้ว' : 'Signed in with Email';
  String get connectGoogleForSyncTitle =>
      isThai ? 'เชื่อมต่อ Google เพื่อซิงค์ข้อมูล' : 'Connect Google for sync';
  String get connectGoogleForSyncSubtitle => isThai
      ? 'เชื่อมบัญชี Google ได้ทุกเมื่อ ข้อมูลทั้งหมดในเครื่องจะถูกผูกกับบัญชีของคุณอย่างปลอดภัย'
      : 'Link your Google account anytime. All data saved on this device will stay safely linked to your account.';
  String get connectGoogleButton =>
      isThai ? 'เชื่อมต่อบัญชี Google' : 'Connect Google account';
  String get backupNowButton => isThai ? 'สำรองข้อมูลตอนนี้' : 'Back up now';
  String get backupButtonRunning =>
      isThai ? 'กำลังสำรองข้อมูล...' : 'Backing up...';
  String get accountUidLabel => isThai ? 'รหัสบัญชี' : 'Account ID';
  String get unlinkGoogleAccount =>
      isThai ? 'ยกเลิกการเชื่อมต่อ Google' : 'Unlink Google account';
  String get unlinkGoogleConfirmTitle =>
      isThai ? 'ยกเลิกการเชื่อมต่อบัญชี Google?' : 'Unlink Google account?';
  String get unlinkGoogleConfirmBody => isThai
      ? 'ข้อมูลสัตว์เลี้ยงและกิจกรรมทั้งหมดบนเครื่องนี้จะยังคงอยู่ หากคุณเคยเข้าสู่ระบบด้วยอีเมลมาก่อน ระบบจะกลับไปใช้บัญชีอีเมลนั้นให้อัตโนมัติ'
      : 'All pets, events, and reminders saved on this device will stay intact. If you signed in with Email earlier, your Email session will be restored.';
  String get unlinkAction => isThai ? 'ยกเลิกการเชื่อมต่อ' : 'Unlink';
  String get deleteAccount => isThai ? 'ลบบัญชี' : 'Delete account';
  String get backupComplete =>
      isThai ? 'สำรองข้อมูลเสร็จแล้ว' : 'Backup complete';
  String get backupIncompleteWarning => isThai
      ? 'ยังสำรองไม่เสร็จ ข้อมูลล่าสุดอาจอยู่บนเครื่องนี้เท่านั้น'
      : 'Backup not finished - latest changes may exist only on this device';
  String get cloudBackup => isThai ? 'สำรองข้อมูลบนคลาวด์' : 'Cloud backup';
  String backupSyncedAt(String time) =>
      isThai ? 'สำรองแล้ว · $time' : 'Backed up · $time';
  String get backupSyncing => isThai ? 'กำลังสำรองข้อมูล…' : 'Backing up…';
  String get backupWaiting => isThai
      ? 'รอสำรองข้อมูล · อย่าลบแอปตอนนี้'
      : 'Waiting to back up · keep the app installed';
  String get backupProblem => isThai
      ? 'สำรองไม่สำเร็จ จะลองใหม่เอง · แตะเพื่อลองตอนนี้'
      : 'Backup failed, retrying · tap to retry now';
  String backupUnsyncablePets(int n) => isThai
      ? '$n ตัวยังไม่ถูกสำรอง (บ้านไม่ได้ผูกกับบัญชีนี้)'
      : '$n pet(s) not backed up (household not linked to this account)';
  String get deleteAccountConfirmTitle =>
      isThai ? 'ลบบัญชีของคุณ?' : 'Delete your account?';
  String get deleteAccountConfirmBody => isThai
      ? 'บัญชีของคุณจะถูกปิดและออกจากระบบทันที\n\nคุณมีเวลา 30 วันในการเปลี่ยนใจ เพียงเข้าสู่ระบบด้วยบัญชีเดิมอีกครั้ง ข้อมูลทั้งหมดจะกลับมา\n\nเมื่อครบ 30 วัน บัญชี สัตว์เลี้ยง บันทึก และรูปภาพของคุณจะถูกลบถาวรและไม่สามารถกู้คืนได้ บ้านที่คุณเป็นเจ้าของจะถูกลบสำหรับสมาชิกทุกคน'
      : 'Your account will be closed and you will be signed out.\n\nYou have 30 days to change your mind: sign in again with the same account and everything is restored.\n\nAfter 30 days your account, pets, records and photos are permanently deleted and cannot be recovered. Homes you own are deleted for everyone in them.';
  String get deleteAccountScheduled => isThai
      ? 'ปิดบัญชีแล้ว เข้าสู่ระบบภายใน 30 วันเพื่อกู้คืน'
      : 'Account closed. Sign in within 30 days to restore it.';
  String get enterEmailWarning =>
      isThai ? 'กรุณากรอกอีเมล' : 'Please enter your email';
  String get enterValidEmailWarning =>
      isThai ? 'กรุณากรอกอีเมลให้ถูกต้อง' : 'Please enter a valid email';
  String get enterPasswordWarning => isThai
      ? 'กรุณากรอกรหัสผ่าน (อย่างน้อย 6 ตัวอักษร)'
      : 'Please enter your password (min 6 characters)';
  String get registerTab => isThai ? 'สมัครสมาชิก' : 'Register';
  String get signInTab => isThai ? 'เข้าสู่ระบบ' : 'Sign in';
  String get createAccountButton => isThai ? 'สร้างบัญชี' : 'Create account';
  String get verifyEmailTitle =>
      isThai ? 'ยืนยันอีเมลของคุณ' : 'Verify your email';
  String verifyEmailSubtitle(String email) => isThai
      ? 'ส่งลิงก์ยืนยันไปที่ $email แล้ว กรุณาคลิกลิงก์ในอีเมลเพื่อเปิดใช้งานและเข้าสู่ระบบอัตโนมัติ'
      : 'We sent a verification link to $email. Click the link in your email to activate and sign in automatically.';
  String get iveVerifiedButton =>
      isThai ? 'ยืนยันอีเมลแล้ว' : 'I’ve verified my email';
  String get waitingForVerification =>
      isThai ? 'กำลังรอการยืนยันอีเมล...' : 'Waiting for verification...';
  String get resendVerificationEmail =>
      isThai ? 'ส่งอีเมลยืนยันอีกครั้ง' : 'Resend verification email';
  String resendInSeconds(int seconds) =>
      isThai ? 'ส่งอีกครั้งใน $seconds วินาที' : 'Resend in ${seconds}s';
  String get verificationEmailResent =>
      isThai ? 'ส่งอีเมลยืนยันอีกครั้งแล้ว' : 'Verification email sent again.';
  String get emailNotVerifiedYet => isThai
      ? 'ยังไม่ได้ยืนยันอีเมล กรุณาคลิกลิงก์ในกล่องข้อความก่อน'
      : 'Email not verified yet. Please click the link in your inbox first.';
  String get useAnotherAccount =>
      isThai ? 'ใช้บัญชีอื่น' : 'Use another account';
  String get syncReadyTitle =>
      isThai ? 'เชื่อมต่อการซิงค์คลาวด์แล้ว' : 'Cloud sync connected';
  String get syncReadySubtitle => isThai
      ? 'ข้อมูลสัตว์เลี้ยง กิจกรรม และการแจ้งเตือนถูกเก็บในเครื่องและสำรองซิงค์ขึ้นคลาวด์อัตโนมัติ'
      : 'Your pets, activities, and reminders are stored locally and synced to the cloud automatically.';
  String get signOut => isThai ? 'ออกจากระบบ' : 'Sign out';

  // Event photo upload
  String get eventPhotoLabel =>
      isThai ? 'รูปภาพ (ไม่บังคับ)' : 'Photo (optional)';
  String get deletePhotoConfirmTitle =>
      isThai ? 'ลบรูปภาพนี้?' : 'Delete this photo?';
  String get deletePhotoConfirmBody => isThai
      ? 'คุณต้องการลบรูปภาพนี้ออกจากกิจกรรมหรือไม่?'
      : 'Are you sure you want to remove this photo from the event?';
  String get addEventPhoto => isThai ? 'เพิ่มรูปภาพ' : 'Add photo';
  String get changeEventPhoto => isThai ? 'เปลี่ยนรูป' : 'Change';
  String get removeEventPhoto => isThai ? 'ลบรูป' : 'Remove';
  String get photoFromGallery => isThai ? 'เลือกจากคลังภาพ' : 'Gallery';
  String get photoFromCamera => isThai ? 'ถ่ายรูป' : 'Camera';
  String get freePhotoLimitHint => isThai ? 'อัปโหลดได้ 1 รูป' : '1 photo';
  String get proPhotoLimitHint =>
      isThai ? 'อัปโหลดได้สูงสุด 3 รูป (Premium)' : 'Up to 3 photos (Premium)';
  String get moreDocumentsComingSoon => isThai
      ? 'เอกสารอื่น ๆ จะเพิ่มในเร็ว ๆ นี้'
      : 'More documents will be added soon';
  String get createVetCardSubtitle => isThai
      ? 'สร้างการ์ดสรุปข้อมูลและวัคซีนสำหรับบันทึกหรือส่งให้สัตวแพทย์'
      : 'Generate a shareable pet health & vaccine card for your vet';
  String get imageTooLargeWarning => isThai
      ? 'รูปภาพใหญ่เกินไป กรุณาเลือกรูปอื่น'
      : 'Image is too large. Please choose another photo.';

  // Timeline views
  String get timelineImportant => isThai ? 'สำคัญ' : 'Important';
  String get timelineDaily => isThai ? 'กิจวัตร' : 'Daily';
  String get timelineWeight => isThai ? 'น้ำหนัก' : 'Weight';
  String get heatmapAll => isThai ? 'ทั้งหมด' : 'All';
  String get heatmapMeals => isThai ? 'อาหาร' : 'Meals';
  String get heatmapWater => isThai ? 'น้ำ' : 'Water';
  String get heatmapSnacks => isThai ? 'ขนม' : 'Snacks';
  String get heatmapLess => isThai ? 'น้อย' : 'Less';
  String get heatmapMore => isThai ? 'มาก' : 'More';
  String heatmapDailyAverage(double avg) {
    final formatted = avg == avg.roundToDouble()
        ? avg.toStringAsFixed(0)
        : avg.toStringAsFixed(1);
    return isThai ? 'เฉลี่ย $formatted/วัน' : 'Avg $formatted/day';
  }

  String get noImportantEvents =>
      isThai ? 'ยังไม่มีเหตุการณ์สำคัญ' : 'No important events yet';
  String get noDailyLogsYet => isThai
      ? 'ไม่มีบันทึกอาหาร น้ำ หรือขนมในวันนี้'
      : 'No meal, water, or snack logs';
  String get noWeightLogsYet =>
      isThai ? 'ยังไม่มีบันทึกน้ำหนัก' : 'No weight entries yet';
  String get weightLatest => isThai ? 'ล่าสุด' : 'Latest';
  String get weightChange => isThai ? 'เปลี่ยนแปลง' : 'Change';
  String dayLogsCount(int count) =>
      isThai ? 'บันทึก $count รายการ' : '$count ${count == 1 ? 'log' : 'logs'}';
  String get yesterday => isThai ? 'เมื่อวาน' : 'Yesterday';

  // Calendar week start & reminders detail/edit
  String get weekStartsOn => isThai ? 'เริ่มสัปดาห์' : 'Week start';
  String get weekStartSun => isThai ? 'อา.' : 'Sun';
  String get weekStartMon => isThai ? 'จ.' : 'Mon';
  List<String> weekdayLabels(bool startOnSunday) {
    if (isThai) {
      return startOnSunday
          ? const ['อา', 'จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส']
          : const ['จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส', 'อา'];
    }
    return startOnSunday
        ? const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
        : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  }

  String get newReminderTitle => isThai ? 'เพิ่มการแจ้งเตือน' : 'New reminder';
  String get editReminderTitle =>
      isThai ? 'แก้ไขการแจ้งเตือน' : 'Edit reminder';
  String get saveReminderButton =>
      isThai ? 'บันทึกการแจ้งเตือน' : 'Save reminder';
  String get repeatLabel => isThai ? 'ทำซ้ำ' : 'Repeat';
  String get dueDateLabel => isThai ? 'วันครบกำหนด' : 'Due date';
  String get categoryLabelTitle => isThai ? 'หมวดหมู่' : 'Category';
  String get repeatOnce => isThai ? 'ครั้งเดียว' : 'Once';

  // Weight insights
  String get weightRange3M => isThai ? '3 เดือน' : '3M';
  String get weightRange1Y => isThai ? '1 ปี' : '1Y';
  String get weightRangeAll => isThai ? 'ทั้งหมด' : 'All';
  String get weightNoLogsInRange => isThai
      ? 'ไม่มีบันทึกน้ำหนักในช่วงเวลานี้'
      : 'No weight entries in this range';
  String weightHealthyRangeLabel(String rangeText) =>
      isThai ? 'ช่วงน้ำหนักปกติ: $rangeText' : 'Healthy range: $rangeText';
  String get weightVetGuideNote => isThai
      ? 'เป็นเกณฑ์เบื้องต้นเท่านั้น กรุณาปรึกษาสัตวแพทย์'
      : 'General guide only — consult your vet.';
  String get weightInRange => isThai ? 'อยู่ในเกณฑ์' : 'In range';
  String get weightAboveRange => isThai ? 'สูงกว่าเกณฑ์' : 'Above range';
  String get weightBelowRange => isThai ? 'ต่ำกว่าเกณฑ์' : 'Below range';
  String weightChangeAlert(double pct, int days) => isThai
      ? 'น้ำหนักเปลี่ยน ${pct.abs().toStringAsFixed(0)}% ใน $days วัน ซึ่งมากกว่าปกติ แนะนำให้ปรึกษาสัตวแพทย์'
      : 'Weight changed ${pct.abs().toStringAsFixed(0)}% in $days days. This is a bigger change than usual — consider mentioning it to your vet.';
  String weightTrendUp(String delta) =>
      isThai ? 'เพิ่มขึ้น $delta จากครั้งก่อน' : 'Up $delta since last check';
  String weightTrendDown(String delta) =>
      isThai ? 'ลดลง $delta จากครั้งก่อน' : 'Down $delta since last check';
  String get weightTrendSteady =>
      isThai ? 'คงที่จากครั้งก่อน' : 'Steady since last check';
  String get weightLogAction => isThai ? 'บันทึก' : 'Log';

  // Pet photo cropper
  String get cropPhotoTitle => isThai ? 'ครอบตัดรูปภาพ' : 'Crop photo';
  String get cropPhotoHint => isThai
      ? 'ลากหรือซูมเพื่อจัดตำแหน่งสัตว์เลี้ยง'
      : 'Drag or zoom to frame your pet';
  String get cropMilestonePhotoHint => isThai
      ? 'ลากหรือซูมเพื่อจัดกรอบรูปที่จะแสดงในไทม์ไลน์'
      : 'Drag or zoom to frame the photo for Timeline';
  String get cropPhotoApply => isThai ? 'ใช้รูปนี้' : 'Use photo';
  String get cropPhotoReset => isThai ? 'รีเซ็ต' : 'Reset';
  String get cropPhotoZoom => isThai ? 'ซูม' : 'Zoom';
  String get recropPhoto => isThai ? 'ครอบตัดใหม่' : 'Re-crop';

  // Event forms & details (THB + Category/Subcategory)
  String get eventSubcategoryLabel => isThai ? 'หมวดหมู่ย่อย' : 'Subcategory';
  String get eventTitleLabel => isThai ? 'ชื่อกิจกรรม' : 'Title';
  String get eventNoteLabel =>
      isThai ? 'บันทึกเพิ่มเติม (ไม่บังคับ)' : 'Note (optional)';
  String get eventDoseNoteLabel =>
      isThai ? 'ขนาดยาและบันทึก (ไม่บังคับ)' : 'Dose & notes (optional)';
  String get eventPillsLabel => isThai ? 'จำนวน' : 'Pills';
  String get selectPillsHint => isThai ? 'เลือก' : 'Select';
  String get pillCountSelectorTitle => isThai ? 'จำนวน' : 'Number of pills';
  String get pillCountClearLabel => isThai ? 'ไม่ระบุ' : 'None';
  String pillUnitLabel(int count) =>
      isThai ? 'เม็ด' : (count == 1 ? 'pill' : 'pills');
  String pillCountLabel(int count) =>
      isThai ? '$count เม็ด' : '$count ${count == 1 ? 'pill' : 'pills'}';
  String get eventNoteHint => isThai ? 'เพิ่มรายละเอียด...' : 'Add details...';
  String get eventTimeLabel => isThai ? 'เวลา' : 'Time';
  String get remindMeLabel => isThai ? 'เตือนฉัน' : 'Remind me';
  String get notifyBeforeLabel =>
      isThai ? 'แจ้งเตือนล่วงหน้า' : 'Notify before';
  String get setReminderButton => isThai ? 'ตั้งการเตือน' : 'Set reminder';
  String get remindAgainInLabel =>
      isThai ? 'เตือนอีกครั้งใน' : 'Remind again in';
  String monthsLabel(int months) => isThai ? '$months เดือน' : '$months mo';
  String leadTimeLabel(int minutes) {
    if (minutes <= 0) return isThai ? 'ตรงเวลา' : 'On time';
    if (minutes < 60) return isThai ? '$minutes นาที' : '$minutes min';
    if (minutes < 1440) {
      final h = minutes ~/ 60;
      return isThai ? '$h ชม.' : '$h hr';
    }
    final d = minutes ~/ 1440;
    return isThai ? '$d วัน' : '$d ${d == 1 ? 'day' : 'days'}';
  }

  String sharedNoteHint(String names) => isThai
      ? 'ใช้ร่วมกัน · การแก้ไขมีผลกับ $names'
      : 'Shared · edits apply to $names';
  String get amountThbLabel => isThai ? 'จำนวนเงิน (บาท)' : 'Amount (THB)';
  String get costOptionalThbLabel =>
      isThai ? 'ค่าใช้จ่าย (ไม่บังคับ, บาท)' : 'Cost (optional, THB)';
  String get createFollowUpReminder =>
      isThai ? 'สร้างการแจ้งเตือนครั้งถัดไป' : 'Create follow-up reminder';
  String followUpMonthsLabel(int months) => switch (months) {
    1 => isThai ? '1 เดือน' : '1 mo',
    6 => isThai ? '6 เดือน' : '6 mos',
    _ => isThai ? '1 ปี' : '1 yr',
  };
  String get saveEventButton => isThai ? 'บันทึกกิจกรรม' : 'Save event';
  String get saveChangesButton => isThai ? 'บันทึก' : 'Save changes';
  String get eventDetailDate => isThai ? 'วันที่' : 'Date';
  String get eventDetailWeight => isThai ? 'น้ำหนัก' : 'Weight';
  String get eventDetailPills => isThai ? 'จำนวนเม็ด' : 'Pills';
  String get eventDetailAmount => isThai ? 'จำนวนเงิน' : 'Amount';
  String get eventDetailSubcategory => isThai ? 'หมวดหมู่ย่อย' : 'Subcategory';
  String get eventDetailNote => isThai ? 'บันทึก' : 'Note';
  String noMatchingTypesFor(String query) => isThai
      ? 'ไม่พบหมวดหมู่ที่ตรงกับ "$query"'
      : 'No matching types for "$query"';

  // Weight dots & multi-pet activity / costs
  String get weightDotsLabel => isThai ? 'จุด' : 'Dots';
  String speciesGroupLabel(String species, int count) {
    final norm = species.trim().toLowerCase();
    if (isThai) {
      return '${speciesName(norm)} ($count)';
    }
    final en = switch (norm) {
      'dog' => 'Dogs',
      'cat' => 'Cats',
      'rabbit' => 'Rabbits',
      'bird' => 'Birds',
      'hamster' => 'Hamsters',
      'fish' => 'Fish',
      _ => speciesName(species),
    };
    return '$en ($count)';
  }

  String get splitCostEqually => isThai ? 'หารเท่ากัน' : 'Split equally';
  String get fullAmountEach => isThai ? 'เต็มจำนวนต่อตัว' : 'Full amount each';
  String perPetCostPreview(String amount, int count) =>
      isThai ? '$amount ต่อตัว ($count ตัว)' : '$amount per pet ($count pets)';

  // Dynamic event / profile translations
  String get skipped => isThai ? 'ข้ามแล้ว' : 'Skipped';
  String get lifetime => isThai ? 'ทั้งหมด' : 'Lifetime';
  String get latestWeight => isThai ? 'น้ำหนักล่าสุด' : 'Latest weight';
  String get upcomingTasks => isThai ? 'งานที่กำลังจะถึง' : 'Upcoming tasks';
  String get keyFacts => isThai ? 'ข้อมูลสำคัญ' : 'Key facts';
  String get notSet => isThai ? '-' : '-';
  String get nextReminders => isThai ? 'การแจ้งเตือนถัดไป' : 'NEXT REMINDERS';
  String get vaccinesVisitsCare =>
      isThai ? 'วัคซีน พบหมอ และการดูแล' : 'VACCINES, VISITS & CARE';
  String get microchipLabel => isThai ? 'ไมโครชิป' : 'Microchip';
  String get notesLabel => isThai ? 'บันทึก' : 'Notes';
  String get petNotFound => isThai ? 'ไม่พบสัตว์เลี้ยง' : 'Pet not found';
  String get goBack => isThai ? 'ย้อนกลับ' : 'Go back';
  String get logVetVisit => isThai ? 'บันทึกพบสัตวแพทย์' : 'Log vet visit';
  String get recordsEmptyMessage => isThai
      ? 'เก็บทะเบียนสัตว์เลี้ยง ไมโครชิป และเอกสารคลินิกที่นี่'
      : 'Store licenses, microchip renewals, and clinic notes here';
  String get addRecord => isThai ? 'เพิ่มเอกสาร' : 'Add record';
  String noHealthRecordsFor(String name) => isThai
      ? 'ยังไม่มีประวัติสุขภาพของ $name'
      : 'No health records for $name yet';
  String noExpensesFor(String name) => isThai
      ? 'ยังไม่มีค่าใช้จ่ายของ $name'
      : 'No expenses logged for $name yet';
  String sizeClassLabel(String? size) => switch (size?.trim().toLowerCase()) {
    'small' => isThai ? 'เล็ก' : 'small',
    'large' => isThai ? 'ใหญ่' : 'large',
    null || '' || 'medium' => isThai ? 'กลาง' : 'medium',
    _ => size!,
  };
  String ageDaysOld(int days) => isThai ? 'อายุ $days วัน' : '$days days old';
  String ageMonthsOld(int months) =>
      isThai ? 'อายุ $months เดือน' : '$months mos old';
  String ageYearsOld(int years) =>
      isThai ? 'อายุ $years ปี' : '$years ${years == 1 ? 'yr' : 'yrs'} old';

  // Household name editing, 6-letter invites & 4-member sharing
  String get editHomeName => isThai ? 'แก้ไขชื่อบ้าน' : 'Edit home name';
  String get homeNameLabel => isThai ? 'ชื่อบ้าน' : 'Home name';
  String get homeNameHint => isThai ? 'เช่น บ้านสุขใจ' : 'e.g. Cozy Paws Home';
  String get enterHomeNameWarning =>
      isThai ? 'กรุณากรอกชื่อบ้าน' : 'Please enter a home name';
  String get homeNameSaved =>
      isThai ? 'บันทึกชื่อบ้านแล้ว' : 'Home name updated';
  String get homeInviteCode =>
      isThai ? 'รหัสเชิญ 6 ตัวอักษร' : '6-letter invite code';
  String get homeInviteCodeHint => isThai
      ? 'แชร์รหัสนี้ให้สมาชิกใหม่ส่งคำขอเข้าร่วม (สูงสุด 4 คน)'
      : 'Share this code so members can request to join (up to 4 members)';
  String get copyCode => isThai ? 'คัดลอกรหัส' : 'Copy code';
  String get codeCopied => isThai ? 'คัดลอกรหัสแล้ว' : 'Invite code copied';
  String get regenerateCode => isThai ? 'สร้างรหัสใหม่' : 'New code';
  String membersCount(int current, int max) =>
      isThai ? 'สมาชิก ($current/$max)' : 'Members ($current/$max)';
  String get homeFullBadge => isThai ? 'ครบ 4/4 คนแล้ว' : 'Home full (4/4)';
  String get ownerRole => isThai ? 'เจ้าของบ้าน' : 'Owner';
  String get memberRole => isThai ? 'สมาชิก' : 'Member';
  String get removeMember => isThai ? 'นำออก' : 'Remove';
  String get joinAHome =>
      isThai ? 'ส่งคำขอเข้าร่วมบ้าน' : 'Send invitation by 6-letter code';
  String get enterInviteCodeHint =>
      isThai ? 'กรอกรหัส 6 ตัวอักษร' : 'Enter 6-letter code';
  String get sendInvitationRequest =>
      isThai ? 'ส่งคำขอเข้าร่วม' : 'Send request';
  String get inviteRequestSent => isThai
      ? 'ส่งคำขอเข้าร่วมบ้านแล้ว รอเจ้าของบ้านตอบรับ'
      : 'Request sent! Waiting for the home owner to respond.';
  String get sentRequests => isThai ? 'คำขอที่ส่งไป' : 'Sent requests';
  String get pendingRequests =>
      isThai ? 'คำขอเข้าร่วมที่รออนุมัติ' : 'Pending join requests';
  String get noPendingRequests =>
      isThai ? 'ยังไม่มีคำขอเข้าร่วมในขณะนี้' : 'No pending requests right now';
  String get accept => isThai ? 'ยอมรับ' : 'Accept';
  String get decline => isThai ? 'ปฏิเสธ' : 'Decline';
  String get statusPending => isThai ? 'รอการตอบรับ' : 'Pending';
  String get statusAccepted => isThai ? 'ตอบรับแล้ว' : 'Accepted';
  String get statusDeclined => isThai ? 'ปฏิเสธแล้ว' : 'Declined';
  String get manageHomeAndMembers =>
      isThai ? 'จัดการชื่อบ้านและสมาชิก' : 'Manage home name & members';

  String householdInviteErrorMessage(
    HouseholdInviteError error, {
    int maxHomes = 2,
  }) => switch (error) {
    HouseholdInviteError.invalidCode =>
      isThai
          ? 'กรุณากรอกรหัสตัวอักษรภาษาอังกฤษ 6 ตัว'
          : 'Please enter a valid 6-letter code (A–Z)',
    HouseholdInviteError.codeNotFound =>
      isThai
          ? 'ไม่พบบ้านที่ใช้รหัสนี้'
          : 'No home found with that 6-letter code',
    HouseholdInviteError.alreadyMember =>
      isThai
          ? 'คุณเป็นสมาชิกของบ้านนี้อยู่แล้ว'
          : 'You are already a member of this home',
    HouseholdInviteError.alreadyRequested =>
      isThai
          ? 'คุณได้ส่งคำขอเข้าร่วมบ้านนี้ไปแล้ว'
          : 'You already have a pending request for this home',
    HouseholdInviteError.homeFull =>
      isThai
          ? 'บ้านนี้มีสมาชิกครบ 4 คนแล้ว'
          : 'This home already has the maximum of 4 members',
    HouseholdInviteError.userHomeLimitReached =>
      isThai ? 'สามารถอยู่ได้สูงสุด 2 บ้าน' : 'You can be in at most 2 homes',
    HouseholdInviteError.ownedHomeLimitReached =>
      isThai
          ? 'เป็นเจ้าของบ้านได้สูงสุด 2 บ้าน'
          : 'You can own at most 2 homes',
    HouseholdInviteError.notOwner =>
      isThai
          ? 'เฉพาะเจ้าของบ้านเท่านั้นที่จัดการคำขอได้'
          : 'Only the home owner can perform this action',
  };

  String get selectDate => isThai ? 'เลือกวันที่' : 'Select date';

  // In-app & OS home request notifications
  String get homeNotificationsTitle =>
      isThai ? 'การแจ้งเตือนบ้าน' : 'Home notifications';
  String get markAllRead => isThai ? 'อ่านทั้งหมดแล้ว' : 'Mark all read';
  String get noHomeNotifications =>
      isThai ? 'ยังไม่มีการแจ้งเตือนบ้านในขณะนี้' : 'No home notifications yet';
  String get notifJoinRequestTitle =>
      isThai ? 'คำขอเข้าร่วมบ้านใหม่' : 'New home join request';
  String notifJoinRequestBody(String requesterName, String homeName) => isThai
      ? '$requesterName ขอเข้าร่วมบ้าน $homeName'
      : '$requesterName requested to join $homeName';
  String get notifJoinAcceptedTitle =>
      isThai ? 'คำขอเข้าร่วมบ้านได้รับการยอมรับ' : 'Home request accepted';
  String notifJoinAcceptedBody(String homeName) =>
      isThai ? 'คุณได้เข้าร่วมบ้าน $homeName แล้ว' : 'You joined $homeName';

  // Multi-home switching (max 2), leave & delete home
  String get leaveHome => isThai ? 'ออกจากบ้าน' : 'Leave home';
  String get leaveHomeConfirmTitle =>
      isThai ? 'ออกจากบ้านนี้?' : 'Leave this home?';
  String leaveHomeConfirmBody(String homeName) => isThai
      ? 'คุณจะออกจากบ้าน $homeName และต้องส่งคำขอใหม่หากต้องการกลับเข้าร่วม'
      : 'You will leave $homeName and need a new invite if you want to rejoin.';
  String get deleteHome => isThai ? 'ลบบ้าน' : 'Delete home';
  String get deleteHomeConfirmTitle =>
      isThai ? 'ลบบ้านนี้?' : 'Delete this home?';
  String deleteHomeConfirmBody(String homeName) => isThai
      ? 'บ้าน $homeName และข้อมูลสัตว์เลี้ยงทั้งหมดในบ้านนี้จะถูกลบถาวร'
      : 'This removes $homeName and all pets and records inside it permanently.';
  String get homesLimitNote =>
      isThai ? 'อยู่ได้สูงสุด 2 บ้าน' : 'Up to 2 homes per account';
  String get createHome => isThai ? 'สร้างบ้านใหม่' : 'Create new home';
  String get createAction => isThai ? 'สร้าง' : 'Create';

  // Confirm member removal, email-verified delete home, settings notifications & subscription
  String get removeMemberConfirmTitle =>
      isThai ? 'นำสมาชิกออกจากบ้าน?' : 'Remove member?';
  String removeMemberConfirmBody(String memberName) => isThai
      ? 'คุณต้องการนำ $memberName ออกจากบ้านนี้ใช่หรือไม่?'
      : 'Remove $memberName from this home?';
  String typeEmailToConfirmDelete() => isThai
      ? 'พิมพ์อีเมลเพื่อยืนยันการลบบ้าน'
      : 'Type your email to confirm deletion';
  String get allowNotifications => isThai ? 'อนุญาต' : 'Allow';
  String get disallowNotifications => isThai ? 'ไม่อนุญาต' : 'Do not allow';
  String get notificationsDisabledNote =>
      isThai ? 'ปิดการแจ้งเตือนแล้ว' : 'Notifications disabled';
  String get openDeviceNotificationSettings =>
      isThai ? 'ตั้งค่าการแจ้งเตือนในเครื่อง' : 'Device notification settings';
  String get osNotificationsEnabledHint =>
      isThai ? 'เปิดอยู่ในการตั้งค่าเครื่อง' : 'Allowed in device settings';
  String get osNotificationsDisabledHint => isThai
      ? 'ปิดอยู่ในการตั้งค่าเครื่อง · แตะเพื่อเปิด'
      : 'Off in device settings · tap to open';
  String get notificationsOpenSettingsNote => isThai
      ? 'หากปิดสิทธิ์ไว้ในเครื่อง กรุณาเปิดในการตั้งค่าของระบบเพื่อให้แจ้งเตือนทำงานได้'
      : 'If blocked at the OS level, enable notifications in your device settings.';
  String get editDisplayName =>
      isThai ? 'เปลี่ยนชื่อแสดง' : 'Edit display name';
  String get displayNameLabel => isThai ? 'ชื่อแสดงในแอป' : 'Display name';
  String get displayNameHint =>
      isThai ? 'กรอกชื่อที่ต้องการแสดง' : 'Enter your display name';
  String get enterDisplayNameWarning =>
      isThai ? 'กรุณากรอกชื่อแสดง' : 'Please enter a display name';
  String get displayNameSaved =>
      isThai ? 'บันทึกชื่อแสดงแล้ว' : 'Display name updated';
  String get yourHomesSection =>
      isThai ? 'บ้านทั้งหมดของคุณ' : 'Your households';
  String get activeHomeBadge => isThai ? 'ใช้งานอยู่' : 'Active';
  String get youLabel => isThai ? 'คุณ' : 'You';
  String get subscriptionModalSubtitle => isThai
      ? 'ปลดล็อกฟีเจอร์เพิ่มเติมสำหรับการดูแลสัตว์เลี้ยงและบ้าน'
      : 'Unlock extra capacity for pet memories and shared homes.';
  String get proFeatureMultiPhotoTitle => isThai
      ? 'เพิ่มรูปภาพได้สูงสุด 3 รูปต่อกิจกรรม'
      : 'Up to 3 photos per activity';
  String get proFeatureMultiPhotoDesc => isThai
      ? 'แนบรูปภาพได้สูงสุด 3 รูปในแต่ละกิจกรรมและบันทึกความทรงจำ'
      : 'Attach up to 3 photos to every timeline event and milestone.';
  String get proFeatureMultiHomeTitle =>
      isThai ? 'เข้าร่วมได้ 4 บ้าน' : 'Be in 4 homes';
  String get proFeatureMultiHomeDesc => isThai
      ? 'สลับดูแลสัตว์เลี้ยงระหว่างบ้านได้ไม่จำกัดเกิน 2 บ้าน'
      : 'Join and switch between more than 2 shared homes seamlessly.';
  String get subscriptionComingSoon => isThai
      ? 'แผนสมาชิกพรีเมียมจะเปิดให้บริการเร็ว ๆ นี้'
      : 'Premium plans are coming soon.';
  String get comingSoonBadge => isThai ? 'เร็ว ๆ นี้' : 'Coming soon';
  String get proActiveBadge => isThai ? 'ใช้งานอยู่' : 'ACTIVE';
  String get proManageSubscription =>
      isThai ? 'จัดการการสมัครสมาชิก' : 'Manage subscription';
  String get proOpenPaywallCta =>
      isThai ? 'ดูหน้ารายละเอียดแพ็กเกจทั้งหมด' : 'Compare all Premium plans';
  String get proFeatureWidgetTitle => isThai
      ? 'วิดเจ็ตหน้าจอโฮมแบบกดบันทึกได้ทันที'
      : 'Interactive Home Screen Widget';
  String get proFeatureWidgetDesc => isThai
      ? 'กดติ๊กอาหาร น้ำ ขนม และสลับสัตว์เลี้ยงจากหน้าจอโฮมโดยไม่ต้องเปิดแอป'
      : 'Log meals, water, snacks, and switch pets right from your home screen.';
  String get proPlanYearlyTitle => isThai ? 'รายปี' : 'Yearly';
  String get proPlanYearlySub =>
      isThai ? 'เรียกเก็บรายปี ประหยัดกว่า' : 'Billed annually · Best savings';
  String get proPlanYearlyBadge => isThai
      ? 'ทดลองใช้ฟรี 7 วัน · ประหยัด ~44%'
      : '7-day free trial · Save ~44%';
  String get proBestValueBadge => isThai ? 'คุ้มที่สุด' : 'BEST VALUE';
  String get proPlanMonthlyTitle => isThai ? 'รายเดือน' : 'Monthly';
  String get proPlanMonthlySub =>
      isThai ? 'ยกเลิกได้ทุกเมื่อ' : 'Cancel anytime';
  String get proPlanLifetimeTitle => isThai ? 'ซื้อขาด (ตลอดชีพ)' : 'Lifetime';
  String get proPlanLifetimeSub => isThai
      ? 'จ่ายครั้งเดียว ใช้ฟีเจอร์ Premium ตลอดไป'
      : 'One-time purchase · Premium forever';
  String get proStartTrialCta =>
      isThai ? 'เริ่มทดลองใช้ฟรี 7 วัน' : 'Start 7-day free trial';
  String get proContinueCta =>
      isThai ? 'สมัคร Pet-Tracker Premium' : 'Upgrade to Premium';
  String get proUpgradeCta =>
      isThai ? 'อัปเกรดเป็น Pet-Tracker Premium' : 'Upgrade to Premium';
  String get proRestorePurchases =>
      isThai ? 'กู้คืนการซื้อ' : 'Restore purchases';
  String get proPurchaseSuccess => isThai
      ? 'เปิดใช้งาน Pet-Tracker Premium แล้ว'
      : 'Welcome to Pet-Tracker Premium!';
  String get proRestoreSuccess => isThai
      ? 'กู้คืนสิทธิ์ Premium เรียบร้อยแล้ว'
      : 'Premium subscription restored.';
  String get proRestoreNoneFound => isThai
      ? 'ไม่พบประวัติการสมัคร Premium ในบัญชีนี้'
      : 'No active Premium purchase found for this account.';
  String get proShortBestBadge => isThai ? 'คุ้มสุด' : 'BEST';
  String get proPeriodMonthly => isThai ? 'ต่อเดือน' : 'per month';
  String get proPeriodYearly => isThai ? 'ต่อปี' : 'per year';
  String get proPeriodLifetime => isThai ? 'ครั้งเดียว' : 'one-time';
  String get proPlanUnavailable => isThai
      ? 'ไม่สามารถโหลดข้อมูลแพ็กเกจจาก Store ได้ กรุณาลองใหม่อีกครั้ง'
      : 'Unable to load store plan right now. Please try again.';
  String get todayWidgetsTitle =>
      isThai ? 'วิดเจ็ตการ์ดวันนี้ (Premium)' : 'Today Card Widgets (Premium)';
  String get todayWidgetsSubtitle => isThai
      ? 'เลือกปุ่มบันทึกด่วนเพิ่มเติมบนการ์ดวันนี้'
      : 'Choose extra quick-log tiles to show on your Today card.';
  String get proBadge => 'PREMIUM';
  String get proHomeSharingBannerTitle => isThai
      ? 'ปลดล็อกการแชร์บ้านด้วย Premium'
      : 'Unlock home sharing with Premium';
  String get proHomeSharingBannerDesc => isThai
      ? 'สมัครสมาชิกเพื่อส่งคำขอเข้าร่วมบ้านและจัดการคำขอที่รออนุมัติ'
      : 'Subscribe to send home invitations and manage pending join requests.';
  String get viewSubscriptionFeatures =>
      isThai ? 'ดูฟีเจอร์พรีเมียม' : 'View Premium features';
  String get subscribeToJoinMoreHomes => isThai
      ? 'สมัคร Premium เพื่อเข้าร่วมบ้านเพิ่ม'
      : 'Subscribe to join more homes';

  // Localized months & dates
  String get allMonths => isThai ? 'ทุกเดือน' : 'All months';

  String monthName(int month) {
    const th = [
      'มกราคม',
      'กุมภาพันธ์',
      'มีนาคม',
      'เมษายน',
      'พฤษภาคม',
      'มิถุนายน',
      'กรกฎาคม',
      'สิงหาคม',
      'กันยายน',
      'ตุลาคม',
      'พฤศจิกายน',
      'ธันวาคม',
    ];
    const en = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final idx = (month - 1).clamp(0, 11);
    return isThai ? th[idx] : en[idx];
  }

  String shortMonthName(int month) {
    const th = [
      'ม.ค.',
      'ก.พ.',
      'มี.ค.',
      'เม.ย.',
      'พ.ค.',
      'มิ.ย.',
      'ก.ค.',
      'ส.ค.',
      'ก.ย.',
      'ต.ค.',
      'พ.ย.',
      'ธ.ค.',
    ];
    const en = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final idx = (month - 1).clamp(0, 11);
    return isThai ? th[idx] : en[idx];
  }

  String monthYearLabel(DateTime date) =>
      '${monthName(date.month)} ${date.year}';

  String shortDate(DateTime date) =>
      '${date.day} ${shortMonthName(date.month)}';

  String get selectMonth => isThai ? 'เลือกเดือน' : 'Select month';
  String get deleteEventConfirmTitle =>
      isThai ? 'ลบรายการนี้?' : 'Delete this event?';
  String get deleteEventConfirmBody => isThai
      ? 'รายการนี้จะถูกลบออกจากไทม์ไลน์'
      : 'This event will be removed from your timeline.';

  String get selectAtLeastOnePetWarning => isThai
      ? 'กรุณาเลือกสัตว์เลี้ยงอย่างน้อย 1 ตัว'
      : 'Please select at least one pet';

  // Repeat options & recurring edit/delete confirmation
  String get repeatNone => isThai ? 'ไม่มี' : 'None';
  String get repeatDaily => isThai ? 'ทุกวัน' : 'Daily';
  String get repeatWeekly => isThai ? 'สัปดาห์' : 'Weekly';
  String get repeatMonthly => isThai ? 'เดือน' : 'Monthly';
  String get repeatYearly => isThai ? 'ปี' : 'Yearly';
  String get notifyOffLabel => isThai ? 'ไม่แจ้งเตือน' : 'Off';

  String repeatUnitLabel(String? unit) => switch (unit) {
    'day' => repeatDaily,
    'week' => repeatWeekly,
    'month' => repeatMonthly,
    'year' => repeatYearly,
    _ => repeatNone,
  };

  String get recurringEditTitle =>
      isThai ? 'แก้ไขรายการที่วนซ้ำ' : 'Edit recurring reminder';
  String get recurringEditBody => isThai
      ? 'คุณต้องการแก้ไขเฉพาะรายการนี้ หรือรวมรายการหลังจากนั้นด้วย?'
      : 'Apply changes to this occurrence only, or this and following occurrences?';
  String get recurringDeleteTitle =>
      isThai ? 'ลบรายการที่วนซ้ำ' : 'Delete recurring reminder';
  String get recurringDeleteBody => isThai
      ? 'คุณต้องการลบเฉพาะรายการนี้ หรือรวมรายการหลังจากนั้นด้วย?'
      : 'Delete this occurrence only, or this and following occurrences?';
  String get thisOccurrenceOnly =>
      isThai ? 'เฉพาะรายการนี้' : 'This event only';
  String get thisAndFollowing =>
      isThai ? 'รายการนี้และหลังจากนั้น' : 'This and following';

  // Time format (12h / 24h)
  String get timeFormatLabel => isThai ? 'รูปแบบเวลา' : 'Time format';
  String get timeFormat12h => isThai ? '12 ชม.' : '12h';
  String get timeFormat24h => isThai ? '24 ชม.' : '24h';

  // Reminders calendar & completed items
  String get noRemindersOnDay =>
      isThai ? 'ไม่มีรายการในวันที่เลือก' : 'No reminders on selected day.';
  String get noActiveRemindersYet =>
      isThai ? 'ยังไม่มีรายการที่กำลังจะถึง' : 'No active reminders yet.';
  String get deleteReminderConfirmTitle =>
      isThai ? 'ลบรายการแจ้งเตือน?' : 'Delete reminder?';
  String get deleteReminderConfirmBody => isThai
      ? 'รายการแจ้งเตือนนี้จะถูกลบออก'
      : 'This reminder will be removed.';
  String get completedLabel => isThai ? 'เสร็จแล้ว' : 'Done';

  // Costs monthly / yearly summary
  String get costsMonthly => isThai ? 'รายเดือน' : 'Monthly';
  String get costsYearly => isThai ? 'รายปี' : 'Yearly';
  String get monthlyAverageLabel => isThai ? 'เฉลี่ยต่อเดือน' : 'Monthly avg';
  String get yearlyAverageLabel => isThai ? 'เฉลี่ยต่อปี' : 'Yearly avg';

  // Pet gender
  String get genderLabel => isThai ? 'เพศ' : 'Gender';
  String get genderMale => isThai ? 'ชาย' : 'Male';
  String get genderFemale => isThai ? 'หญิง' : 'Female';
  String genderDisplay(String? gender) => switch (gender) {
    'male' => genderMale,
    'female' => genderFemale,
    _ => notSet,
  };

  String editPetTitle(String name) => isThai ? 'แก้ไข $name' : 'Edit $name';
  String removePetConfirmTitle(String name) =>
      isThai ? 'ลบ $name?' : 'Remove $name?';
  String get removePetConfirmBody => isThai
      ? 'โปรไฟล์สัตว์เลี้ยงนี้จะถูกลบและลบการแจ้งเตือนที่เกี่ยวข้อง'
      : 'This removes the pet profile and pauses their active reminders.';
  String get microchipHint =>
      isThai ? 'รหัสไมโครชิป (ไม่บังคับ)' : 'Optional ID';
  String get petNotesHint => isThai
      ? 'อาการแพ้ เบอร์สัตวแพทย์ หรือข้อมูลเพิ่มเติม...'
      : 'Allergies, vet contact, preferences...';

  String ageYearsMonthsOld(int years, int months) {
    if (years <= 0) return isThai ? '$months เดือน' : '${months}m';
    if (months <= 0) return isThai ? '$years ปี' : '${years}y';
    return isThai ? '$years ปี $months เดือน' : '${years}y ${months}m';
  }

  // Anniversary cards
  String specialDayFor(String name) =>
      isThai ? 'วันพิเศษของ $name' : 'A special day for $name';
  String get anniversaryBirthdayBadge => isThai ? 'วันเกิด' : 'BIRTHDAY';
  String get anniversaryGotchaBadge => isThai ? 'วันรับเลี้ยง' : 'GOTCHA DAY';
  String get anniversary100DaysBadge =>
      isThai ? 'ครบรอบร้อยวัน' : '100-DAY MILESTONE';
  String get anniversaryComingUpHeader =>
      isThai ? 'กำลังจะถึง (ภายใน 7 วัน)' : 'COMING UP (WITHIN 7 DAYS)';
  String turnsYearsToday(String name, int years) =>
      isThai ? '$name อายุครบ $years ขวบ' : '$name turns $years today';
  String turnsYears(String name, int years) =>
      isThai ? '$name อายุครบ $years ขวบ' : '$name turns $years';
  String yearsTogetherTitle(String name, int years) => isThai
      ? '$name: อยู่ด้วยกันมา $years ปี'
      : '$name: $years ${years == 1 ? 'year' : 'years'} together';
  String daysTogetherTitle(String name, int days) =>
      isThai ? '$name: อยู่ด้วยกันมา $days วัน' : '$name: $days days together';
  String bornOn(String date) => isThai ? 'เกิด $date' : 'Born $date';
  String adoptedOn(String date) => isThai ? 'รับเลี้ยง $date' : 'Adopted $date';
  String get logMilestoneAction => isThai ? 'บันทึกก้าวสำคัญ' : 'Log milestone';
  String get addPhotoAction => isThai ? 'เพิ่มรูปภาพ' : 'Add photo';
  String get addMemoryAction => isThai ? 'เพิ่มความทรงจำ' : 'Add memory';
  String get daysUnit => isThai ? 'วัน' : 'days';

  // Life events & Memorial
  String get lifeEventsHeader => isThai ? 'เหตุการณ์สำคัญ' : 'LIFE EVENTS';
  String get markAsPassedAway =>
      isThai ? 'บันทึกการจากไป' : 'Mark as passed away';
  String get markAsPassedAwayHint => isThai
      ? 'ประวัติและรูปภาพทั้งหมดยังคงอยู่'
      : 'Keeps all history and photos.';
  String get deletePetAction => isThai ? 'ลบสัตว์เลี้ยง' : 'Delete pet';
  String get deletePetHint => isThai
      ? 'การลบจะนำสัตว์เลี้ยงและบันทึกทั้งหมดออก'
      : 'Delete removes the pet and every record.';
  String markPassedAwayTitle(String name) =>
      isThai ? 'บันทึกการจากไปของ $name?' : 'Mark $name as passed away?';
  String markPassedAwayBody(String name) => isThai
      ? 'ขอแสดงความเสียใจ ประวัติ รูปภาพ และค่าใช้จ่ายของ $name จะยังคงอยู่ในแอป'
      : "We are so sorry. $name's history, photos and costs stay in the app.";
  String get memorialNoteLabel => isThai ? 'ข้อความรำลึก' : 'Memorial note';
  String memorialNoteHint(String name) => isThai
      ? 'ข้อความสั้น ๆ เพื่อระลึกถึง $name (แก้ไขได้)'
      : 'A few words to remember $name (can change later)';
  String get whatChangesTitle => isThai ? 'สิ่งที่จะเปลี่ยนไป' : 'What changes';
  String get whatChangesRemindersStop => isThai
      ? 'หยุดการแจ้งเตือนและการดูแลทั้งหมด'
      : 'Care reminders and notifications stop';
  String whatChangesMemorialCard(String name) => isThai
      ? '$name จะย้ายไปแสดงในการ์ดรำลึก'
      : '$name moves to a memorial card';
  String get whatChangesCanUndo =>
      isThai ? 'คุณสามารถยกเลิกได้ทุกเมื่อ' : 'You can undo this at any time';
  String get inLovingMemoryBadge =>
      isThai ? 'ด้วยรักและคิดถึง' : 'IN LOVING MEMORY';
  String get viewMemoriesAction => isThai ? 'ดูความทรงจำ' : 'View memories';
  String remindersTurnedOffNote(String name) => isThai
      ? 'ปิดการแจ้งเตือนการดูแลของ $name แล้ว'
      : 'Care reminders for $name are turned off.';
  String get restoreFromMemorial =>
      isThai ? 'ยกเลิกสถานะการจากไป' : 'Restore pet';
  String rememberingPetTitle(String name) =>
      isThai ? 'ระลึกถึง $name' : 'Remembering $name';
  String get rememberingPetSubtitle =>
      isThai ? 'ค่อย ๆ ใช้เวลาตามที่ต้องการนะ' : 'Take all the time you need.';
  String get dismissAction => isThai ? 'ซ่อน' : 'Dismiss';
  String memoriesCountLabel(int count) => isThai
      ? '$count ความทรงจำ'
      : '$count ${count == 1 ? 'memory' : 'memories'}';

  // Veterinary Record ID card (Pet Overview)
  String get vetRecordHeader =>
      isThai ? 'ประวัติสัตวแพทย์' : 'VETERINARY RECORD';
  String get vetRecordBorn => isThai ? 'วันเกิด' : 'BORN';
  String get vetRecordSize => isThai ? 'ขนาด' : 'SIZE';
  String get vetRecordWeight => isThai ? 'น้ำหนัก' : 'WEIGHT';
  String get vetRecordMicrochip => isThai ? 'ไมโครชิป' : 'MICROCHIP';
  String get vetRecordVaccines => isThai ? 'วัคซีน' : 'VACCINES';
  String get vetRecordNoVaccines =>
      isThai ? 'ยังไม่มีประวัติวัคซีน' : 'No vaccine records yet';
  String vetRecordNextDue(String date) =>
      isThai ? 'ครั้งถัดไป $date' : 'Next $date';
  String get vetRecordFooter => isThai
      ? 'แชร์จาก Pet Tracker ข้อมูลบันทึกโดยเจ้าของสัตว์เลี้ยง'
      : 'Shared from Pet Tracker. Information provided by the owner.';
  String get createVetCard =>
      isThai ? 'สร้างการ์ดสัตว์เลี้ยง' : 'Create vet card';
  String get downloadVetCard =>
      isThai ? 'ดาวน์โหลดการ์ดข้อมูล' : 'Download vet card';
  String vetCardSavedSnack(String path) =>
      isThai ? 'บันทึกรูปการ์ดแล้ว: $path' : 'Saved vet card: $path';
  String get vetCardSaveFailed =>
      isThai ? 'ไม่สามารถบันทึกการ์ดได้' : 'Could not save vet card';

  // Pet Planet

  String planetName(String species) => switch (species.trim().toLowerCase()) {
    'dog' => isThai ? 'หมา' : 'Dog',
    'cat' => isThai ? 'แมว' : 'Cat',
    'rabbit' => isThai ? 'กระต่าย' : 'Rabbit',
    'bird' => isThai ? 'นก' : 'Bird',
    _ => isThai ? 'เพื่อนซี้' : 'Friends',
  };
  String planetTag(String planet) => isThai ? 'ดาว$planet' : '$planet planet';
  String planetJoined(String pet, String planet) => isThai
      ? '$pet ไปอยู่ที่ดาว$planetแล้ว'
      : '$pet has joined the $planet planet';
  String planetFriendsBody(String count, String planet, String pet) => isThai
      ? 'ตอนนี้มีเพื่อนบนดาว$planetแล้ว $count ตัว $pet จะไม่โดดเดี่ยวเลย'
      : 'There are already $count friends on the $planet planet. $pet will never be alone.';
  String planetWithFamily(String pet, String names, String planet) => isThai
      ? '$pet ไปอยู่กับ $names บนดาว$planet'
      : '$pet joins $names on the $planet planet.';
  String planetWelcome(String planet) =>
      isThai ? 'ยินดีต้อนรับสู่ดาว$planet' : 'Welcome to the $planet planet.';
  String get tapAnywhereToClose =>
      isThai ? 'แตะที่ใดก็ได้เพื่อปิด' : 'Tap anywhere to close';
}
