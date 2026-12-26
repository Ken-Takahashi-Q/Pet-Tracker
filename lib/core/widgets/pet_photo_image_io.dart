import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'lazy_photo_support.dart';
import 'photo_crop_ref.dart';

/// Renders a local file, cached `data:` URL, `storage:` lazy ref, or network
/// image with [fallback] on error. When [applyCrop] is true and [path] carries
/// a `#crop=` fragment, renders only the cropped window non-destructively.
Widget buildPetPhotoImage(
  String path, {
  BoxFit fit = BoxFit.cover,
  required double width,
  double? height,
  bool applyCrop = false,
  String? eventId,
  required Widget fallback,
}) {
  final basePath = stripPhotoCropFragment(path);
  final crop = applyCrop ? parsePhotoCropFragment(path) : null;
  final lower = basePath.toLowerCase();

  if (lower.startsWith('storage:')) {
    return LazyStoragePhotoImage(
      storageRef: basePath,
      eventId: eventId,
      width: width,
      height: height,
      fit: fit,
      crop: crop,
      fallback: fallback,
      nonDataUrlBuilder: (ctx, resolved) => buildPetPhotoImage(
        crop != null ? withPhotoCropFragment(resolved, crop) : resolved,
        fit: fit,
        width: width,
        height: height,
        applyCrop: crop != null,
        fallback: fallback,
      ),
    );
  }

  if (lower.startsWith('data:')) {
    final bytes = decodeCachedDataUrlBytes(basePath);
    if (bytes == null) return fallback;
    if (crop != null) {
      return CroppedPhotoBox(
        crop: crop,
        width: width,
        height: height,
        child: Builder(
          builder: (context) => Image.memory(
            bytes,
            fit: BoxFit.fill,
            cacheWidth: computeDecodeCacheWidth(context, width, crop: crop),
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => fallback,
          ),
        ),
      );
    }
    return Builder(
      builder: (context) => Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        cacheWidth: computeDecodeCacheWidth(context, width),
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }

  if (lower.startsWith('http://') ||
      lower.startsWith('https://') ||
      lower.startsWith('blob:')) {
    if (crop != null) {
      return CroppedPhotoBox(
        crop: crop,
        width: width,
        height: height,
        child: Image.network(
          basePath,
          fit: BoxFit.fill,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }
    return Image.network(
      basePath,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, _, _) => fallback,
    );
  }

  final file = File(basePath);
  if (!file.existsSync()) return fallback;
  if (crop != null) {
    return CroppedPhotoBox(
      crop: crop,
      width: width,
      height: height,
      child: Builder(
        builder: (context) => Image.file(
          file,
          fit: BoxFit.fill,
          cacheWidth: computeDecodeCacheWidth(context, width, crop: crop),
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
  return Builder(
    builder: (context) => Image.file(
      file,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: computeDecodeCacheWidth(context, width),
      errorBuilder: (_, _, _) => fallback,
    ),
  );
}

/// Reads raw image bytes from a local file path, cached `data:` URL, or
/// lazily resolved `storage:` reference (stripping any `#crop=` fragment).
Future<Uint8List?> readPetPhotoBytes(String path) async {
  final trimmed = stripPhotoCropFragment(path).trim();
  if (trimmed.isEmpty) return null;
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('data:')) {
    return decodeCachedDataUrlBytes(trimmed);
  }
  if (lower.startsWith('storage:')) {
    final resolved = await resolveStoragePhoto(trimmed);
    if (resolved != null && !resolved.toLowerCase().startsWith('storage:')) {
      return readPetPhotoBytes(resolved);
    }
    return null;
  }
  final file = File(trimmed);
  if (!file.existsSync()) return null;
  try {
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}
