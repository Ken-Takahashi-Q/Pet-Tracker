import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'pet_photo_image.dart';
import 'photo_viewer.dart';

/// Maximum byte size per encoded event photo (~218 KB base64) so up to 3 Pro
/// photos fit inside Firestore's 750,000-char inline media limit.
const int kMaxSingleEventPhotoBytes = 160 * 1024;

/// Maximum total serialized character length for `Event.mediaRef` /
/// `Pet.photoRef` stored inline in Firestore.
const int kMaxTotalInlineMediaChars = 700000;

/// Detects a common image MIME type from [bytes] magic headers.
String detectImageMimeType(Uint8List bytes) {
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
    return 'image/jpeg';
  }
  if (bytes.length >= 4 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return 'image/jpeg';
}

/// Encodes raw image [bytes] into a syncable inline `data:` URL, downscaling
/// progressively when needed to stay within [maxBytes].
Future<String?> encodeEventPhotoDataUrl(
  Uint8List bytes, {
  int maxBytes = kMaxSingleEventPhotoBytes,
}) async {
  if (bytes.isEmpty) return null;
  if (bytes.lengthInBytes <= maxBytes) {
    final mime = detectImageMimeType(bytes);
    return 'data:$mime;base64,${base64Encode(bytes)}';
  }

  ui.Codec? codec;
  ui.Image? source;
  try {
    codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    source = frame.image;
    final srcW = source.width.toDouble();
    final srcH = source.height.toDouble();
    if (srcW <= 0 || srcH <= 0) return null;

    for (final maxDim in const <int>[720, 512, 384, 256]) {
      final scale = math.min(1.0, maxDim / math.max(srcW, srcH));
      final targetW = math.max(1, (srcW * scale).round());
      final targetH = math.max(1, (srcH * scale).round());

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawImageRect(
        source,
        ui.Rect.fromLTWH(0, 0, srcW, srcH),
        ui.Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
      final picture = recorder.endRecording();
      final resized = await picture.toImage(targetW, targetH);
      picture.dispose();
      try {
        final byteData = await resized.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (byteData != null && byteData.lengthInBytes <= maxBytes) {
          final pngBytes = byteData.buffer.asUint8List();
          return 'data:image/png;base64,${base64Encode(pngBytes)}';
        }
      } finally {
        resized.dispose();
      }
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    source?.dispose();
    codec?.dispose();
  }
}

/// Converts any readable local file path(s) inside [rawMediaRef] into inline
/// `data:` URLs so legacy event photos or pet photos sync across devices.
/// Returns `null` if nothing needed conversion or conversion failed.
Future<String?> normalizeMediaRefForSync(
  String? rawMediaRef, {
  int maxSingleBytes = kMaxSingleEventPhotoBytes,
}) async {
  final trimmed = rawMediaRef?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;

  final refs = decodeEventMediaRefs(trimmed);
  if (refs.isEmpty) return null;

  var changed = false;
  final updated = <String>[];
  for (final ref in refs) {
    final lower = ref.toLowerCase();
    if (lower.startsWith('data:') ||
        lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('blob:')) {
      updated.add(ref);
      continue;
    }
    final bytes = await readPetPhotoBytes(ref);
    if (bytes == null || bytes.isEmpty) {
      updated.add(ref);
      continue;
    }
    final encoded = await encodeEventPhotoDataUrl(
      bytes,
      maxBytes: maxSingleBytes,
    );
    if (encoded != null) {
      updated.add(encoded);
      changed = true;
    } else {
      updated.add(ref);
    }
  }

  if (!changed) return null;
  final nextEncoded = encodeEventMediaRefs(updated);
  if (nextEncoded == null || nextEncoded.length > kMaxTotalInlineMediaChars) {
    return null;
  }
  return nextEncoded;
}
