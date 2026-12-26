import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../core/widgets/photo_crop_ref.dart';
import '../../core/widgets/photo_viewer.dart';
import '../local/local_media_cache.dart';

/// Keeps photos as data URLs locally (offline, UI unchanged) and as
/// `storage:<path>` references in Firestore. Preserves `#crop=...` fragments
/// non-destructively across uploads and downloads.
class MediaStore {
  static const String scheme = 'storage:';
  static const int _maxBytes = 1024 * 1024;
  static const Duration _timeout = Duration(seconds: 30);

  final Set<String> _uploaded = <String>{};

  static String _hash(String dataUrl) =>
      sha1.convert(utf8.encode(stripPhotoCropFragment(dataUrl))).toString();

  Future<String?> toRemote(
    String? raw,
    String ownerId,
    String householdId,
  ) async {
    if (raw == null) return null;
    final refs = decodeEventMediaRefs(raw);
    if (!refs.any((r) {
      final base = stripPhotoCropFragment(r);
      return base.startsWith('data:') || extractManagedMediaHash(base) != null;
    })) {
      return raw;
    }
    final result = <String>[];
    for (final ref in refs) {
      final base = stripPhotoCropFragment(ref);
      final cropFragment = extractRawPhotoCropFragment(ref) ?? '';
      final managedHash = extractManagedMediaHash(base);
      if (managedHash != null) {
        final path = 'users/$ownerId/households/$householdId/media/$managedHash';
        if (!_uploaded.contains(path)) {
          final managed = await readManagedMediaFile(base);
          if (managed == null) {
            result.add(ref);
            continue;
          }
          await FirebaseStorage.instance
              .ref(path)
              .putData(
                managed.bytes,
                SettableMetadata(contentType: managed.mimeType),
              )
              .timeout(_timeout);
          _uploaded.add(path);
        }
        result.add('$scheme$path$cropFragment');
        continue;
      }
      if (!base.startsWith('data:')) {
        result.add(ref);
        continue;
      }
      final path =
          'users/$ownerId/households/$householdId/media/${_hash(base)}';
      if (!_uploaded.contains(path)) {
        final data = UriData.parse(base);
        await FirebaseStorage.instance
            .ref(path)
            .putData(
              data.contentAsBytes(),
              SettableMetadata(contentType: data.mimeType),
            )
            .timeout(_timeout);
        _uploaded.add(path);
      }
      result.add('$scheme$path$cropFragment');
    }
    return encodeEventMediaRefs(result);
  }

  /// Index of photos already on this device (stripped of `#crop=`), so they are
  /// not downloaded again.
  static Map<String, String> index(Iterable<String?> localRefs) => {
    for (final raw in localRefs)
      for (final ref in decodeEventMediaRefs(raw))
        if (stripPhotoCropFragment(ref).startsWith('data:'))
          _hash(ref): stripPhotoCropFragment(ref)
        else if (isExistingManagedMediaFile(ref))
          extractManagedMediaHash(ref)!: stripPhotoCropFragment(ref),
  };

  /// Same value for a data URL and its stored reference (plus crop metadata),
  /// so downloading a photo later does not look like a local edit while crop
  /// adjustments still trigger sync.
  static String canonical(String raw) {
    final refs = decodeEventMediaRefs(raw);
    if (!refs.any((r) {
      final b = stripPhotoCropFragment(r);
      return b.startsWith('data:') ||
          b.startsWith(scheme) ||
          extractManagedMediaHash(b) != null;
    })) {
      return raw;
    }
    return [
      for (final r in refs)
        () {
          final base = stripPhotoCropFragment(r);
          final crop = extractRawPhotoCropFragment(r) ?? '';
          if (base.startsWith('data:')) return '${_hash(base)}$crop';
          if (base.startsWith(scheme)) return '${base.split('/').last}$crop';
          final managedHash = extractManagedMediaHash(base);
          if (managedHash != null) return '$managedHash$crop';
          return r;
        }(),
    ].join('|');
  }

  /// Downloads a single `storage:<path>` object (without scheme) on demand.
  Future<String?> downloadSingle(String storagePath) async {
    final path = storagePath.startsWith(scheme)
        ? storagePath.substring(scheme.length)
        : storagePath;
    try {
      final object = FirebaseStorage.instance.ref(path);
      final meta = await object.getMetadata().timeout(_timeout);
      final bytes = await object.getData(_maxBytes).timeout(_timeout);
      if (bytes == null) return null;
      return await persistDownloadedMediaBytes(
        bytes,
        mimeType: meta.contentType ?? 'image/jpeg',
        knownHash: path.split('/').last,
      );
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
      return null;
    }
  }

  Future<String?> toLocal(
    String? raw,
    Map<String, String> onDevice, {
    bool download = false,
  }) async {
    if (raw == null) return null;
    final refs = decodeEventMediaRefs(raw);
    if (!refs.any((r) => stripPhotoCropFragment(r).startsWith(scheme))) {
      return raw;
    }
    final result = <String>[];
    for (final ref in refs) {
      final base = stripPhotoCropFragment(ref);
      final cropFragment = extractRawPhotoCropFragment(ref) ?? '';
      if (!base.startsWith(scheme)) {
        result.add(ref);
        continue;
      }
      final path = base.substring(scheme.length);
      var local = onDevice[path.split('/').last];
      if (local == null && download) {
        local = await downloadSingle(path);
      }
      result.add(local != null ? '$local$cropFragment' : ref);
    }
    return encodeEventMediaRefs(result);
  }
}
