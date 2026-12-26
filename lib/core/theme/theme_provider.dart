import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Supported UI languages.
enum AppLanguage {
  en(Locale('en'), 'English'),
  th(Locale('th'), 'ไทย');

  const AppLanguage(this.locale, this.nativeName);

  final Locale locale;
  final String nativeName;
}

/// Persists and exposes the active app language (English or Thai).
final languageProvider = StateNotifierProvider<LanguageNotifier, AppLanguage>((
  ref,
) {
  return LanguageNotifier();
});

class LanguageNotifier extends StateNotifier<AppLanguage> {
  LanguageNotifier() : super(AppLanguage.en) {
    _load();
  }

  static const _key = 'app_language';
  bool _userChanged = false;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged || !mounted) return;
    final stored = prefs.getString(_key);
    state = stored == 'th' ? AppLanguage.th : AppLanguage.en;
  }

  Future<void> setLanguage(AppLanguage language) async {
    _userChanged = true;
    state = language;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, language.name);
  }
}

/// Persists and exposes the active app theme mode (System, Light, or Dark).
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((
  ref,
) {
  return ThemeModeNotifier();
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.system) {
    _load();
  }

  static const _key = 'theme_mode';
  bool _userChanged = false;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged || !mounted) return;
    final stored = prefs.getString(_key);
    state = switch (stored) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _userChanged = true;
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, mode.name);
  }
}

/// Persists and exposes the preferred weight unit ('kg' or 'lb').
final weightUnitProvider = StateNotifierProvider<WeightUnitNotifier, String>((
  ref,
) {
  return WeightUnitNotifier();
});

class WeightUnitNotifier extends StateNotifier<String> {
  WeightUnitNotifier() : super('kg') {
    _load();
  }

  static const _key = 'weight_unit';
  bool _userChanged = false;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged || !mounted) return;
    final stored = prefs.getString(_key);
    if (stored == 'kg' || stored == 'lb') {
      state = stored!;
    }
  }

  Future<void> setUnit(String unit) async {
    if (unit != 'kg' && unit != 'lb') return;
    _userChanged = true;
    state = unit;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, unit);
  }
}

/// First day of the week displayed in calendar grids (default: Sunday).
enum CalendarWeekStart { sunday, monday }

/// Persists and exposes the preferred calendar week start day.
final weekStartProvider =
    StateNotifierProvider<WeekStartNotifier, CalendarWeekStart>((ref) {
      return WeekStartNotifier();
    });

class WeekStartNotifier extends StateNotifier<CalendarWeekStart> {
  WeekStartNotifier() : super(CalendarWeekStart.sunday) {
    _load();
  }

  static const _key = 'calendar_week_start';
  bool _userChanged = false;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged || !mounted) return;
    final stored = prefs.getString(_key);
    state = stored == 'monday'
        ? CalendarWeekStart.monday
        : CalendarWeekStart.sunday;
  }

  Future<void> setWeekStart(CalendarWeekStart weekStart) async {
    _userChanged = true;
    state = weekStart;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, weekStart.name);
  }
}

/// Persists whether OS/local notifications are allowed by the user.
final notificationsEnabledProvider =
    StateNotifierProvider<NotificationsEnabledNotifier, bool>((ref) {
      return NotificationsEnabledNotifier();
    });

class NotificationsEnabledNotifier extends StateNotifier<bool> {
  NotificationsEnabledNotifier() : super(true) {
    _load();
  }

  static const _key = 'notifications_enabled';
  bool _userChanged = false;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged || !mounted) return;
    final stored = prefs.getBool(_key);
    if (stored != null) {
      state = stored;
    }
  }

  Future<void> setEnabled(bool enabled) async {
    _userChanged = true;
    state = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, enabled);
  }

  Future<void> syncFromOs(bool enabled) async {
    if (state == enabled && _userChanged) return;
    _userChanged = true;
    if (mounted) {
      state = enabled;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, enabled);
  }
}

/// Persists whether times are displayed in 24-hour format (true) or 12-hour (false).
final use24HourFormatProvider =
    StateNotifierProvider<Use24HourFormatNotifier, bool>((ref) {
      return Use24HourFormatNotifier();
    });

class Use24HourFormatNotifier extends StateNotifier<bool> {
  Use24HourFormatNotifier() : super(true) {
    _load();
  }

  static const _key = 'use_24_hour_format';
  bool _userChanged = false;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged || !mounted) return;
    final stored = prefs.getBool(_key);
    if (stored != null) {
      state = stored;
    }
  }

  Future<void> setUse24Hour(bool use24Hour) async {
    _userChanged = true;
    state = use24Hour;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, use24Hour);
  }
}

/// Persists the last selected reminder notification lead time in minutes.
/// `-1` means Off, `0` means On time, positive values are minutes before due.
final lastReminderLeadMinutesProvider =
    StateNotifierProvider<LastReminderLeadMinutesNotifier, int>((ref) {
      return LastReminderLeadMinutesNotifier();
    });

class LastReminderLeadMinutesNotifier extends StateNotifier<int> {
  LastReminderLeadMinutesNotifier() : super(0) {
    _loadFuture = _load();
  }

  static const _key = 'last_reminder_lead_minutes';
  static const List<int> validOptions = [-1, 0, 15, 30, 60, 360, 1440];

  bool _userChanged = false;
  int _latestValue = 0;
  late final Future<void> _loadFuture;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged) return;
    final stored = prefs.getInt(_key);
    if (stored != null && (stored < 0 || validOptions.contains(stored))) {
      final normalized = stored < 0 ? -1 : stored;
      _latestValue = normalized;
      if (mounted) {
        state = normalized;
      }
    }
  }

  Future<int> ensureLoaded() async {
    await _loadFuture;
    return _latestValue;
  }

  Future<void> setLeadMinutes(int leadMinutes) async {
    final normalized = leadMinutes < 0 ? -1 : leadMinutes;
    _userChanged = true;
    _latestValue = normalized;
    if (mounted) {
      state = normalized;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, normalized);
  }
}

/// Whether the active user holds an active Pro subscription.
final isSubscribedProvider = StateProvider<bool>((ref) => false);
