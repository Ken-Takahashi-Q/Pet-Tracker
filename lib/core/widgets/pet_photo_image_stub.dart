import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'lazy_photo_support.dart';
import 'photo_crop_ref.dart';

/// Renders a picked web blob/data URL, `storage:` lazy ref, or network image
/// with [fallback] on error.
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

/// Reads raw image bytes from an inline `data:` URL or `storage:` ref on web.
Future<Uint8List?> readPetPhotoBytes(String path) async {
  final trimmed = stripPhotoCropFragment(path).trim();
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('data:')) {
    return decodeCachedDataUrlBytes(trimmed);
  }
  if (lower.startsWith('storage:')) {
    final resolved = await resolveStoragePhoto(trimmed);
    if (resolved != null && resolved.toLowerCase().startsWith('data:')) {
      return decodeCachedDataUrlBytes(resolved);
    }
    return null;
  }
  return null;
}
