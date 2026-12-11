import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// Renders a local file or network/data image with [fallback] on error.
Widget buildPetPhotoImage(
  String path, {
  required double width,
  required double height,
  required Widget fallback,
}) {
  final lower = path.toLowerCase();
  if (lower.startsWith('http://') ||
      lower.startsWith('https://') ||
      lower.startsWith('blob:') ||
      lower.startsWith('data:')) {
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
