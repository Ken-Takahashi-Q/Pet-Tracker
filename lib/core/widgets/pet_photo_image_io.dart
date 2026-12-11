import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Renders a local file or network/data image with [fallback] on error.
Widget buildPetPhotoImage(
  String path, {
  required double width,
  required double height,
  required Widget fallback,
}) {
  final lower = path.toLowerCase();
  if (lower.startsWith('data:')) {
    try {
      final bytes = UriData.parse(path).contentAsBytes();
      return Image.memory(
        bytes,
        width: width,
        height: height,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback,
      );
    } catch (_) {
      return fallback;
    }
  }
  if (lower.startsWith('http://') ||
      lower.startsWith('https://') ||
      lower.startsWith('blob:')) {
    return Image.network(
      path,
      width: width,
      height: height,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }
  final file = File(path);
  if (!file.existsSync()) return fallback;
  return Image.file(
    file,
    width: width,
    height: height,
    fit: BoxFit.cover,
    errorBuilder: (_, _, _) => fallback,
  );
}

/// Reads raw image bytes from a local file path or inline `data:` URL.
Future<Uint8List?> readPetPhotoBytes(String path) async {
  final trimmed = path.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.toLowerCase().startsWith('data:')) {
    try {
      return UriData.parse(trimmed).contentAsBytes();
    } catch (_) {
      return null;
    }
  }
  final file = File(trimmed);
  if (!file.existsSync()) return null;
  try {
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}
