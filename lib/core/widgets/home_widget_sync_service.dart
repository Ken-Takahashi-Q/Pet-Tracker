import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/local/app_database.dart';
import '../../data/local/tables.dart';
import '../../domain/meal.dart';

const String kAndroidWidgetProviderName = 'PetTrackerWidgetProvider';
const String kWidgetDirtyPrefsKey = 'home_widget_dirty_v1';

/// Returns `true` and clears the flag if the Home Screen Widget wrote to SQLite
/// in a background isolate since the app was last active.
Future<bool> consumeHomeWidgetDirtyFlag() async {
  if (kIsWeb) return false;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final dirty = prefs.getBool(kWidgetDirtyPrefsKey) ?? false;
    if (dirty) {
      await prefs.setBool(kWidgetDirtyPrefsKey, false);
    }
    return dirty;
  } catch (_) {
    return false;
  }
}

Future<bool> _isThaiLanguage() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getString('app_language') == 'th';
  } catch (_) {
    return false;
  }
}

/// Registers the background callback for interactive Android Home Screen Widgets.
Future<void> registerHomeWidgetCallback() async {
  if (kIsWeb) return;
  try {
    await HomeWidget.registerInteractivityCallback(
      homeWidgetBackgroundCallback,
    );
  } catch (e) {
    debugPrint('HomeWidget callback registration skipped: $e');
  }
}

/// Clears all account-specific widget data and displays a neutral sign-in state.
Future<void> clearHomeWidgetData() async {
  if (kIsWeb) return;
  try {
    for (final key in [
      'account_id',
      'household_id',
      'household_name',
      'household_ids',
      'household_names',
      'pet_id',
      'pet_name',
      'weight_label',
      'next_reminder_text',
    ]) {
      await HomeWidget.saveWidgetData<String>(key, '');
    }
    await HomeWidget.saveWidgetData<int>('pet_count', 0);
    await HomeWidget.saveWidgetData<int>('household_count', 0);
    await HomeWidget.saveWidgetData<bool>('is_pro', false);
    await HomeWidget.saveWidgetData<bool>('breakfast_done', false);
    await HomeWidget.saveWidgetData<bool>('lunch_done', false);
    await HomeWidget.saveWidgetData<bool>('dinner_done', false);
    await HomeWidget.saveWidgetData<int>('snack_count', 0);
    await HomeWidget.saveWidgetData<int>('water_count', 0);
    await HomeWidget.saveWidgetData<String>(
      'pet_name',
      'Sign in to Pet Tracker',
    );
    await HomeWidget.saveWidgetData<String>(
      'next_reminder_text',
      'Sign in to view your pets',
    );
    await HomeWidget.updateWidget(androidName: kAndroidWidgetProviderName);
  } catch (e) {
    debugPrint('HomeWidget clear skipped: $e');
  }
}

/// Pushes the active pet's daily care summary into the native Home Screen Widget.
Future<void> syncHomeWidgetData({
  required String? householdId,
  required List<Pet> pets,
  required List<Event> todayEvents,
  required List<Reminder> upcomingReminders,
  required Event? latestWeight,
  required String weightUnit,
  required bool isPro,
  String? preferredPetId,
  String? householdName,
}) async {
  if (kIsWeb) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    String? accountId;
    final rawAuth = prefs.getString('auth_user_v1');
    if (rawAuth != null && rawAuth.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawAuth);
        if (decoded is Map<String, dynamic>) {
          accountId = decoded['id'] as String?;
        }
      } catch (_) {}
    }
    await HomeWidget.saveWidgetData<String>('account_id', accountId ?? '');
    await HomeWidget.saveWidgetData<String>('household_id', householdId ?? '');
    if (householdName != null) {
      await HomeWidget.saveWidgetData<String>('household_name', householdName);
    }
    final activePets = pets.where((p) => p.passedAwayAt == null).toList();
    if (activePets.isEmpty) {
      await HomeWidget.saveWidgetData<String>(
        'household_id',
        householdId ?? '',
      );
      await HomeWidget.saveWidgetData<String>('pet_id', '');
      await HomeWidget.saveWidgetData<String>('pet_name', 'Pet Tracker');
      await HomeWidget.saveWidgetData<int>('pet_count', 0);
      await HomeWidget.saveWidgetData<bool>('breakfast_done', false);
      await HomeWidget.saveWidgetData<bool>('lunch_done', false);
      await HomeWidget.saveWidgetData<bool>('dinner_done', false);
      await HomeWidget.saveWidgetData<int>('snack_count', 0);
      await HomeWidget.saveWidgetData<int>('water_count', 0);
      await HomeWidget.saveWidgetData<String>('weight_label', '—');
      await HomeWidget.saveWidgetData<String>(
        'next_reminder_text',
        'Add your first pet to start tracking',
      );
      await HomeWidget.saveWidgetData<bool>('is_pro', isPro);
      await HomeWidget.updateWidget(androidName: kAndroidWidgetProviderName);
      return;
    }

    final savedPetId =
        preferredPetId ?? await HomeWidget.getWidgetData<String>('pet_id');
    final activePet =
        activePets.where((p) => p.id == savedPetId).firstOrNull ??
        activePets.first;

    final now = DateTime.now();
    final petToday = todayEvents
        .where(
          (e) =>
              e.petId == activePet.id &&
              e.deletedAt == null &&
              e.occurredAt.year == now.year &&
              e.occurredAt.month == now.month &&
              e.occurredAt.day == now.day,
        )
        .toList();

    bool hasMealSlot(MealSlot slot) => petToday.any(
      (e) =>
          e.type == EventType.meal &&
          (e.subcategoryId == slot.name || e.title.toLowerCase() == slot.name),
    );

    final snackCount = petToday
        .where(
          (e) =>
              e.type == EventType.treat ||
              (e.type == EventType.meal &&
                  (e.subcategoryId == MealSlot.snack.name ||
                      e.title.toLowerCase() == MealSlot.snack.name)),
        )
        .length;

    final waterCount = petToday.where((e) => e.type == EventType.water).length;

    final weightVal = latestWeight?.value;
    final weightLabel = weightVal != null
        ? (weightUnit == 'lb'
              ? '${(weightVal * 2.20462).toStringAsFixed(1)} lb'
              : '${weightVal.toStringAsFixed(1)} kg')
        : '—';

    final petReminders = upcomingReminders
        .where((r) => r.petId == activePet.id)
        .toList();
    final nextRem = petReminders.firstOrNull ?? upcomingReminders.firstOrNull;
    final nextReminderText = nextRem == null
        ? 'All caught up'
        : '${nextRem.title} · ${_formatShortDue(nextRem.nextDue, now)}';

    final isThai = await _isThaiLanguage();
    final dateLabel = isThai ? 'วันนี้' : 'Today';

    await HomeWidget.saveWidgetData<String>(
      'household_id',
      householdId ?? activePet.householdId,
    );
    await HomeWidget.saveWidgetData<String>('pet_id', activePet.id);
    await HomeWidget.saveWidgetData<String>('pet_name', activePet.name);
    await HomeWidget.saveWidgetData<int>('pet_count', activePets.length);
    await HomeWidget.saveWidgetData<String>('date_label', dateLabel);
    await HomeWidget.saveWidgetData<String>(
      'label_breakfast',
      isThai ? 'มื้อเช้า' : 'Breakfast',
    );
    await HomeWidget.saveWidgetData<String>(
      'label_lunch',
      isThai ? 'มื้อกลางวัน' : 'Lunch',
    );
    await HomeWidget.saveWidgetData<String>(
      'label_dinner',
      isThai ? 'มื้อเย็น' : 'Dinner',
    );
    await HomeWidget.saveWidgetData<String>(
      'label_snack',
      isThai ? 'ของว่าง' : 'Snack',
    );
    await HomeWidget.saveWidgetData<String>(
      'label_water',
      isThai ? 'ดื่มน้ำ' : 'Drink water',
    );
    await HomeWidget.saveWidgetData<String>(
      'label_weight',
      isThai ? 'น้ำหนัก' : 'Weight',
    );
    await HomeWidget.saveWidgetData<bool>(
      'breakfast_done',
      hasMealSlot(MealSlot.breakfast),
    );
    await HomeWidget.saveWidgetData<bool>(
      'lunch_done',
      hasMealSlot(MealSlot.lunch),
    );
    await HomeWidget.saveWidgetData<bool>(
      'dinner_done',
      hasMealSlot(MealSlot.dinner),
    );
    await HomeWidget.saveWidgetData<int>('snack_count', snackCount);
    await HomeWidget.saveWidgetData<int>('water_count', waterCount);
    await HomeWidget.saveWidgetData<String>('weight_label', weightLabel);
    await HomeWidget.saveWidgetData<String>('weight_unit', weightUnit);
    await HomeWidget.saveWidgetData<String>(
      'next_reminder_text',
      nextReminderText,
    );
    await HomeWidget.saveWidgetData<bool>('is_pro', isPro);

    await HomeWidget.updateWidget(androidName: kAndroidWidgetProviderName);
  } catch (e) {
    debugPrint('HomeWidget sync skipped: $e');
  }
}

/// Runs in a background isolate when the user taps an action on the Android
/// Home Screen Widget (toggle Breakfast/Lunch/Dinner, +/- Snack, +/- Water,
/// or switch pet) without opening the app.
@pragma('vm:entry-point')
Future<void> homeWidgetBackgroundCallback(Uri? uri) async {
  if (uri == null || kIsWeb) return;
  if (uri.scheme != 'pettracker' || uri.host != 'action') return;

  final isPro = await HomeWidget.getWidgetData<bool>('is_pro') ?? false;
  final action = uri.queryParameters['type'];
  final householdId = await HomeWidget.getWidgetData<String>('household_id');
  final widgetAccountId =
      await HomeWidget.getWidgetData<String>('account_id') ?? '';
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  String? signedInAccountId;
  final rawAuth = prefs.getString('auth_user_v1');
  if (rawAuth != null && rawAuth.isNotEmpty) {
    try {
      final decoded = jsonDecode(rawAuth);
      if (decoded is Map<String, dynamic>) {
        signedInAccountId = decoded['id'] as String?;
      }
    } catch (_) {}
  }
  if (signedInAccountId == null ||
      signedInAccountId.isEmpty ||
      widgetAccountId.isEmpty ||
      signedInAccountId != widgetAccountId) {
    await clearHomeWidgetData();
    return;
  }
  if (action == 'next_household') {
    await _switchWidgetHousehold(
      currentHouseholdId: householdId,
      accountId: signedInAccountId,
      isPro: isPro,
    );
    return;
  }

  final savedPetId =
      uri.queryParameters['petId'] ??
      await HomeWidget.getWidgetData<String>('pet_id');
  final weightUnit =
      await HomeWidget.getWidgetData<String>('weight_unit') ?? 'kg';

  if (householdId == null || householdId.isEmpty) return;

  final db = AppDatabase();
  try {
    // Stamp createdBy from cached auth user so background logs sync cleanly.
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawAuth = prefs.getString('auth_user_v1');
      if (rawAuth != null && rawAuth.isNotEmpty) {
        final decoded = jsonDecode(rawAuth);
        if (decoded is Map<String, dynamic>) {
          final uid = decoded['id'] as String?;
          if (uid != null && uid.isNotEmpty) {
            db.currentUserId = uid;
          }
        }
      }
    } catch (_) {}

    final pets = await db.watchPets(householdId).first;
    final activePets = pets.where((p) => p.passedAwayAt == null).toList();
    if (activePets.isEmpty) return;
    final orderedIds =
        prefs.getStringList('pet_order_household_$householdId') ?? const [];
    final rank = <String, int>{
      for (var i = 0; i < orderedIds.length; i++) orderedIds[i]: i,
    };
    activePets.sort((a, b) {
      final ai = rank[a.id];
      final bi = rank[b.id];
      if (ai != null && bi != null) return ai.compareTo(bi);
      if (ai != null) return -1;
      if (bi != null) return 1;
      return a.createdAt.compareTo(b.createdAt);
    });

    var targetPet =
        activePets.where((p) => p.id == savedPetId).firstOrNull ??
        activePets.first;

    final now = DateTime.now();

    if (action == 'next_pet' && activePets.length > 1) {
      final idx = activePets.indexWhere((p) => p.id == targetPet.id);
      targetPet = activePets[(idx + 1) % activePets.length];
    } else if (action == 'breakfast' ||
        action == 'lunch' ||
        action == 'dinner') {
      final slot = switch (action) {
        'breakfast' => MealSlot.breakfast,
        'lunch' => MealSlot.lunch,
        _ => MealSlot.dinner,
      };
      final todayEvents = await db.watchTodayEvents(householdId).first;
      final existing = todayEvents
          .where(
            (e) =>
                e.petId == targetPet.id &&
                e.type == EventType.meal &&
                (e.subcategoryId == slot.name ||
                    e.title.toLowerCase() == slot.name),
          )
          .toList();
      if (existing.isEmpty) {
        await db.addEvent(
          householdId: householdId,
          petId: targetPet.id,
          type: EventType.meal,
          title: slot.label,
          subcategoryId: slot.name,
          occurredAt: now,
        );
      } else {
        for (final e in existing) {
          await db.softDeleteEvent(e.id);
        }
      }
    } else if (action == 'snack') {
      await db.addEvent(
        householdId: householdId,
        petId: targetPet.id,
        type: EventType.meal,
        title: MealSlot.snack.label,
        subcategoryId: MealSlot.snack.name,
        occurredAt: now,
      );
    } else if (action == 'snack_dec') {
      final todayEvents = await db.watchTodayEvents(householdId).first;
      final snacks = todayEvents
          .where(
            (e) =>
                e.petId == targetPet.id &&
                (e.type == EventType.treat ||
                    (e.type == EventType.meal &&
                        (e.subcategoryId == MealSlot.snack.name ||
                            e.title.toLowerCase() == MealSlot.snack.name))),
          )
          .toList();
      if (snacks.isNotEmpty) {
        await db.softDeleteEvent(snacks.first.id);
      }
    } else if (action == 'water') {
      await db.addEvent(
        householdId: householdId,
        petId: targetPet.id,
        type: EventType.water,
        title: EventType.water.label,
        occurredAt: now,
      );
    } else if (action == 'water_dec') {
      final todayEvents = await db.watchTodayEvents(householdId).first;
      final waters = todayEvents
          .where((e) => e.petId == targetPet.id && e.type == EventType.water)
          .toList();
      if (waters.isNotEmpty) {
        await db.softDeleteEvent(waters.first.id);
      }
    }

    if (action != null && action != 'next_pet') {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(kWidgetDirtyPrefsKey, true);
      } catch (_) {}
    }

    final refreshedToday = await db.watchTodayEvents(householdId).first;
    final refreshedReminders = await db
        .watchUpcomingReminders(householdId)
        .first;
    final latestWeight = await db.watchLatestWeight(targetPet.id).first;

    await syncHomeWidgetData(
      householdId: householdId,
      pets: pets,
      todayEvents: refreshedToday,
      upcomingReminders: refreshedReminders,
      latestWeight: latestWeight,
      weightUnit: weightUnit,
      isPro: isPro,
      preferredPetId: targetPet.id,
    );
  } catch (e) {
    debugPrint('HomeWidget background action failed: $e');
  } finally {
    await db.close();
  }
}

/// Cycles to the next cached household from the Android widget and
/// persists the same selection key used by [SelectedHouseholdNotifier].
Future<void> _switchWidgetHousehold({
  required String? currentHouseholdId,
  required String accountId,
  required bool isPro,
}) async {
  final rawIds = await HomeWidget.getWidgetData<String>('household_ids');
  final rawNames = await HomeWidget.getWidgetData<String>('household_names');
  if (rawIds == null || rawIds.isEmpty) return;

  List<String> ids;
  List<String> names;
  try {
    ids = (jsonDecode(rawIds) as List<dynamic>).cast<String>();
    names = rawNames == null
        ? <String>[]
        : (jsonDecode(rawNames) as List<dynamic>).cast<String>();
  } catch (_) {
    return;
  }
  if (ids.length < 2) return;

  final currentIndex = ids.indexOf(currentHouseholdId ?? '');
  final nextIndex = currentIndex < 0 ? 0 : (currentIndex + 1) % ids.length;
  final nextHouseholdId = ids[nextIndex];
  final nextHouseholdName = nextIndex < names.length
      ? names[nextIndex]
      : 'My household';

  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('selected_household_$accountId', nextHouseholdId);

  final db = AppDatabase();
  try {
    db.currentUserId = accountId;
    final pets = await db.watchPets(nextHouseholdId).first;
    final activePets = pets.where((pet) => pet.passedAwayAt == null).toList();
    final todayEvents = await db.watchTodayEvents(nextHouseholdId).first;
    final reminders = await db.watchUpcomingReminders(nextHouseholdId).first;
    final latestWeight = activePets.isEmpty
        ? null
        : await db.watchLatestWeight(activePets.first.id).first;

    await syncHomeWidgetData(
      householdId: nextHouseholdId,
      pets: pets,
      todayEvents: todayEvents,
      upcomingReminders: reminders,
      latestWeight: latestWeight,
      weightUnit: await HomeWidget.getWidgetData<String>('weight_unit') ?? 'kg',
      isPro: isPro,
      preferredPetId: activePets.firstOrNull?.id,
      householdName: nextHouseholdName,
    );
  } catch (e) {
    debugPrint('HomeWidget household switch failed: $e');
  } finally {
    await db.close();
  }
}

String _formatShortDue(DateTime due, DateTime now) {
  final hh = due.hour.toString().padLeft(2, '0');
  final mm = due.minute.toString().padLeft(2, '0');
  final today = DateTime(now.year, now.month, now.day);
  final dueDay = DateTime(due.year, due.month, due.day);
  final diff = dueDay.difference(today).inDays;
  if (diff == 0) return 'Today $hh:$mm';
  if (diff == 1) return 'Tomorrow $hh:$mm';
  return '${due.day} ${_shortMonth(due.month)} $hh:$mm';
}

String _shortMonth(int month) {
  const names = [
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
  return names[(month - 1).clamp(0, 11)];
}
