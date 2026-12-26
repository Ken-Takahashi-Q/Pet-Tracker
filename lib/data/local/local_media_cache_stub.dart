import 'dart:convert';
import 'dart:typed_data';

/// Debug override (no-op on web/stub targets).
void setDebugMediaCacheDirectory(String? directoryPath) {}

/// Extracts a managed 40-char lowercase SHA-1 hash from a `/pet_media/` ref.
String? extractManagedMediaHash(String ref) => null;

/// Returns `true` if [ref] points to an existing managed file on disk.
bool isExistingManagedMediaFile(String ref) => false;

/// Reads bytes and metadata for a managed local cache file (no-op on stub).
Future<({Uint8List bytes, String mimeType, String hash})?> readManagedMediaFile(
  String ref,
) async => null;

/// Returns [rawMediaRef] unchanged on targets without filesystem access.
Future<String?> offloadMediaRefsToDisk(String? rawMediaRef) async =>
    rawMediaRef;

/// Returns an inline `data:` URL on targets without filesystem access.
Future<String> persistDownloadedMediaBytes(
  Uint8List bytes, {
  required String mimeType,
  String? knownHash,
}) async => 'data:$mimeType;base64,${base64Encode(bytes)}';

/// Returns [rawMediaRef] unchanged on targets without filesystem access.
Future<String?> inlineManagedMediaRefsForExport(String? rawMediaRef) async =>
    rawMediaRef;

/// No-op on targets without filesystem access.
Future<void> pruneUnreferencedManagedMediaFiles(Set<String> activeHashes) async {}

/// No-op on targets without filesystem access.
Future<void> clearAllManagedMediaFiles() async {}
