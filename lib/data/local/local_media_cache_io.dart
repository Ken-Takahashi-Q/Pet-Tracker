import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/widgets/photo_crop_ref.dart';
import '../../core/widgets/photo_viewer.dart';

const String _mediaDirName = 'pet_media';
final RegExp _managedFileNamePattern = RegExp(
  r'^([0-9a-f]{40})\.(jpg|png|webp)$',
);
final RegExp _sha1HexPattern = RegExp(r'^[0-9a-f]{40}$');

String? _debugBaseDir;
Directory? _resolvedMediaDir;
bool _unavailable = false;

/// Overrides the base directory for deterministic unit tests and resets cached
/// directory resolution state.
void setDebugMediaCacheDirectory(String? directoryPath) {
  _debugBaseDir = directoryPath;
  _resolvedMediaDir = null;
  _unavailable = false;
}

String _extForMime(String mimeType) {
  final lower = mimeType.toLowerCase();
  if (lower.contains('png')) return 'png';
  if (lower.contains('webp')) return 'webp';
  return 'jpg';
}

String _mimeForExt(String ext) => switch (ext.toLowerCase()) {
  'png' => 'image/png',
  'webp' => 'image/webp',
  _ => 'image/jpeg',
};

Future<Directory?> _ensureMediaDir() async {
  if (_unavailable) return null;
  final cached = _resolvedMediaDir;
  if (cached != null) return cached;

  try {
    final String basePath;
    if (_debugBaseDir != null && _debugBaseDir!.isNotEmpty) {
      basePath = _debugBaseDir!;
    } else {
      final supportDir = await getApplicationSupportDirectory();
      basePath = supportDir.path;
    }
    final dir = Directory('$basePath${Platform.pathSeparator}$_mediaDirName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _resolvedMediaDir = dir;
    return dir;
  } catch (_) {
    _unavailable = true;
    return null;
  }
}

/// Extracts the 40-char lowercase SHA-1 hash from a managed `/pet_media/` path,
/// or `null` if [ref] is not a managed cache file path.
String? extractManagedMediaHash(String ref) {
  final normalized = stripPhotoCropFragment(ref).replaceAll('\\', '/');
  final marker = '/$_mediaDirName/';
  final idx = normalized.lastIndexOf(marker);
  if (idx < 0) return null;
  final fileName = normalized.substring(idx + marker.length);
  final match = _managedFileNamePattern.firstMatch(fileName);
  return match?.group(1);
}

/// Returns `true` if [ref] points to an existing managed file on disk.
bool isExistingManagedMediaFile(String ref) {
  if (extractManagedMediaHash(ref) == null) return false;
  final cleanPath = stripPhotoCropFragment(ref);
  try {
    return File(cleanPath).existsSync();
  } catch (_) {
    return false;
  }
}

/// Reads raw bytes, MIME type, and SHA-1 hash from a managed local cache file.
Future<({Uint8List bytes, String mimeType, String hash})?> readManagedMediaFile(
  String ref,
) async {
  final hash = extractManagedMediaHash(ref);
  if (hash == null) return null;
  final cleanPath = stripPhotoCropFragment(ref);
  final file = File(cleanPath);
  try {
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    final dot = cleanPath.lastIndexOf('.');
    final ext = dot >= 0 ? cleanPath.substring(dot + 1) : 'jpg';
    return (bytes: bytes, mimeType: _mimeForExt(ext), hash: hash);
  } catch (_) {
    return null;
  }
}

Future<File> _writeAtomically(Directory dir, String name, Uint8List bytes) async {
  final target = File('${dir.path}${Platform.pathSeparator}$name');
  if (target.existsSync() && target.lengthSync() > 0) {
    return target;
  }
  final tmp = File(
    '${dir.path}${Platform.pathSeparator}$name.${DateTime.now().microsecondsSinceEpoch}.tmp',
  );
  try {
    await tmp.writeAsBytes(bytes, flush: true);
    return await tmp.rename(target.path);
  } catch (_) {
    try {
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
    if (target.existsSync() && target.lengthSync() > 0) {
      return target;
    }
    rethrow;
  }
}

/// Offloads inline `data:` URLs inside [rawMediaRef] into managed files under
/// `<ApplicationSupportDirectory>/pet_media/<sha1>.<ext>`, preserving any
/// `#crop=` fragments. Falls back transparently to [rawMediaRef] if disk cache
/// is unavailable (e.g. headless widget tests without `path_provider`).
Future<String?> offloadMediaRefsToDisk(String? rawMediaRef) async {
  if (rawMediaRef == null || rawMediaRef.isEmpty) return rawMediaRef;
  final refs = decodeEventMediaRefs(rawMediaRef);
  if (refs.isEmpty) return rawMediaRef;
  if (!refs.any((r) => stripPhotoCropFragment(r).toLowerCase().startsWith('data:'))) {
    return rawMediaRef;
  }

  final dir = await _ensureMediaDir();
  if (dir == null) return rawMediaRef;

  var changed = false;
  final updated = <String>[];
  for (final ref in refs) {
    final base = stripPhotoCropFragment(ref);
    final cropFragment = extractRawPhotoCropFragment(ref) ?? '';
    if (!base.toLowerCase().startsWith('data:')) {
      updated.add(ref);
      continue;
    }
    try {
      // Hash MUST match MediaStore._hash (SHA-1 of cropped-stripped data URL).
      final hash = sha1.convert(utf8.encode(base)).toString();
      final data = UriData.parse(base);
      final bytes = data.contentAsBytes();
      final ext = _extForMime(data.mimeType);
      final file = await _writeAtomically(dir, '$hash.$ext', bytes);
      updated.add('${file.path}$cropFragment');
      changed = true;
    } catch (_) {
      updated.add(ref);
    }
  }

  if (!changed) return rawMediaRef;
  return encodeEventMediaRefs(updated) ?? rawMediaRef;
}

/// Saves downloaded photo bytes into `<baseDir>/pet_media/<hash>.<ext>` when
/// disk storage is available; otherwise returns an inline `data:` URL.
Future<String> persistDownloadedMediaBytes(
  Uint8List bytes, {
  required String mimeType,
  String? knownHash,
}) async {
  final dir = await _ensureMediaDir();
  final dataUrl = 'data:$mimeType;base64,${base64Encode(bytes)}';
  if (dir == null) return dataUrl;

  try {
    final candidateHash = knownHash?.toLowerCase();
    final hash =
        (candidateHash != null && _sha1HexPattern.hasMatch(candidateHash))
        ? candidateHash
        : sha1.convert(utf8.encode(dataUrl)).toString();
    final ext = _extForMime(mimeType);
    final file = await _writeAtomically(dir, '$hash.$ext', bytes);
    return file.path;
  } catch (_) {
    return dataUrl;
  }
}

/// Converts any managed `/pet_media/<hash>.<ext>` references back to inline
/// `data:` URLs for portable JSON exports.
Future<String?> inlineManagedMediaRefsForExport(String? rawMediaRef) async {
  if (rawMediaRef == null || rawMediaRef.isEmpty) return rawMediaRef;
  final refs = decodeEventMediaRefs(rawMediaRef);
  if (refs.isEmpty) return rawMediaRef;
  if (!refs.any((r) => extractManagedMediaHash(r) != null)) {
    return rawMediaRef;
  }

  var changed = false;
  final updated = <String>[];
  for (final ref in refs) {
    final cropFragment = extractRawPhotoCropFragment(ref) ?? '';
    final managed = await readManagedMediaFile(ref);
    if (managed != null) {
      updated.add(
        'data:${managed.mimeType};base64,${base64Encode(managed.bytes)}$cropFragment',
      );
      changed = true;
    } else {
      updated.add(ref);
    }
  }

  if (!changed) return rawMediaRef;
  return encodeEventMediaRefs(updated) ?? rawMediaRef;
}

/// Deletes managed media files whose SHA-1 hash is not in [activeHashes].
Future<void> pruneUnreferencedManagedMediaFiles(
  Set<String> activeHashes,
) async {
  final dir = await _ensureMediaDir();
  if (dir == null) return;
  try {
    if (!await dir.exists()) return;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final hash = extractManagedMediaHash(entity.path);
      if (hash != null && !activeHashes.contains(hash)) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }
  } catch (_) {}
}

/// Deletes the managed media cache directory completely.
Future<void> clearAllManagedMediaFiles() async {
  final dir = _resolvedMediaDir ?? await _ensureMediaDir();
  if (dir == null) return;
  try {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {}
}
