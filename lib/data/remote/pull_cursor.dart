import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, per collection, the newest server `syncedAt` already merged.
class PullCursor {
  PullCursor._(this.key, this._micros, this._fullAt, this.isFull);

  static const String prefix = 'sync.cursor.';

  /// A periodic full pull catches documents written without `syncedAt`
  /// (older app versions, manual repairs).
  static const Duration fullEvery = Duration(days: 90);

  final String key;
  final Map<String, int> _micros;
  int _fullAt;
  final bool isFull;
  bool _fromCache = false;

  static Future<PullCursor> load(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$prefix$scope';
    final raw = prefs.getString(key);
    if (raw == null) return PullCursor._(key, {}, 0, true);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final fullAt = json['fullAt'] as int;
    final age = DateTime.now().millisecondsSinceEpoch - fullAt;
    return PullCursor._(
      key,
      Map<String, int>.from(json['micros'] as Map),
      fullAt,
      age > fullEvery.inMilliseconds,
    );
  }

  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      await prefs.remove(k);
    }
  }

  static Future<void> clear(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$prefix$scope');
  }

  Future<QuerySnapshot<Map<String, dynamic>>> fetch(
    String name,
    Query<Map<String, dynamic>> query,
  ) async {
    final since = Timestamp.fromMicrosecondsSinceEpoch(_micros[name] ?? 0);
    final snap = await (isFull
            ? query
            : query.where('syncedAt', isGreaterThan: since))
        .get();
    if (snap.metadata.isFromCache) {
      _fromCache = true;
      return snap;
    }
    var newest = _micros[name] ?? 0;
    for (final doc in snap.docs) {
      final at = doc.data()['syncedAt'];
      if (doc.metadata.hasPendingWrites || at is! Timestamp) continue;
      if (at.microsecondsSinceEpoch > newest) {
        newest = at.microsecondsSinceEpoch;
      }
    }
    _micros[name] = newest;
    return snap;
  }

  /// Call only after the pulled records are saved locally.
  Future<void> commit() async {
    if (_fromCache) return;
    if (isFull) _fullAt = DateTime.now().millisecondsSinceEpoch;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode({'fullAt': _fullAt, 'micros': _micros}));
  }
}
