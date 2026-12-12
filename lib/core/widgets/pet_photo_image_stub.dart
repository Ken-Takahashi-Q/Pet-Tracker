import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Renders a picked web blob/data URL image with [fallback] on error.
Widget buildPetPhotoImage(
  String path, {
  BoxFit fit = BoxFit.cover,
  required double width,
  double? height,
  required Widget fallback,
}) {
  if (path.toLowerCase().startsWith('data:')) {
    try {
      final bytes = UriData.parse(path).contentAsBytes();
      return Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback,
      );
    } catch (_) {
      return fallback;
    }
  }
  return Image.network(
    path,
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (_, _, _) => fallback,
  );
}

/// Reads raw image bytes from an inline `data:` URL on web.
Future<Uint8List?> readPetPhotoBytes(String path) async {
  final trimmed = path.trim();
  if (trimmed.toLowerCase().startsWith('data:')) {
    try {
      return UriData.parse(trimmed).contentAsBytes();
    } catch (_) {
      return null;
    }
  }
  return null;
}
