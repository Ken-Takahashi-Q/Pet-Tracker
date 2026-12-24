import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../core/widgets/photo_viewer.dart';

/// Keeps photos as data URLs locally (offline, UI unchanged) and as
/// `storage:<path>` references in Firestore.
class MediaStore {
  static const String scheme = 'storage:';
  static const int _maxBytes = 1024 * 1024;
  static const Duration _timeout = Duration(seconds: 30);

  final Set<String> _uploaded = <String>{};

  static String _hash(String dataUrl) =>
      sha1.convert(utf8.encode(dataUrl)).toString();

  Future<String?> toRemote(String? raw, String ownerId, String householdId) async {
    if (raw == null) return null;
    final refs = decodeEventMediaRefs(raw);
    if (!refs.any((r) => r.startsWith('data:'))) return raw;
    final result = <String>[];
    for (final ref in refs) {
      if (!ref.startsWith('data:')) {
        result.add(ref);
        continue;
      }
      final path =
          'users/$ownerId/households/$householdId/media/${_hash(ref)}';
      if (!_uploaded.contains(path)) {
        final data = UriData.parse(ref);
        await FirebaseStorage.instance
            .ref(path)
            .putData(
              data.contentAsBytes(),
              SettableMetadata(contentType: data.mimeType),
            )
            .timeout(_timeout);
        _uploaded.add(path);
      }
      result.add('$scheme$path');
    }
    return encodeEventMediaRefs(result);
  }

  /// Index of photos already on this device, so they are not downloaded again.
  static Map<String, String> index(Iterable<String?> localRefs) => {
    for (final raw in localRefs)
      for (final ref in decodeEventMediaRefs(raw))
        if (ref.startsWith('data:')) _hash(ref): ref,
  };

  /// Same value for a data URL and its stored reference, so downloading a
  /// photo later does not look like a local edit.
  static String canonical(String raw) {
    final refs = decodeEventMediaRefs(raw);
    if (!refs.any((r) => r.startsWith('data:') || r.startsWith(scheme))) {
      return raw;
    }
    return [
      for (final r in refs)
        if (r.startsWith('data:'))
          _hash(r)
        else if (r.startsWith(scheme))
          r.split('/').last
        else
          r,
    ].join('|');
  }

  Future<String?> toLocal(
    String? raw,
    Map<String, String> onDevice, {
    bool download = false,
  }) async {
    if (raw == null) return null;
    final refs = decodeEventMediaRefs(raw);
    if (!refs.any((r) => r.startsWith(scheme))) return raw;
    final result = <String>[];
    for (final ref in refs) {
      if (!ref.startsWith(scheme)) {
        result.add(ref);
        continue;
      }
      final path = ref.substring(scheme.length);
      var local = onDevice[path.split('/').last];
      if (local == null && download) {
        try {
          final object = FirebaseStorage.instance.ref(path);
          final meta = await object.getMetadata().timeout(_timeout);
          final bytes = await object.getData(_maxBytes).timeout(_timeout);
          if (bytes != null) {
            local =
                'data:${meta.contentType ?? 'image/jpeg'};base64,${base64Encode(bytes)}';
          }
        } on FirebaseException catch (e) {
          if (e.code != 'object-not-found') rethrow;
        }
      }
      result.add(local ?? ref);
    }
    return encodeEventMediaRefs(result);
  }
}
