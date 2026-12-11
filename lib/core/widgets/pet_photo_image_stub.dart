import 'package:material_ui/material_ui.dart';

/// Renders a picked web blob/data URL image with [fallback] on error.
Widget buildPetPhotoImage(
  String path, {
  required double width,
  required double height,
  required Widget fallback,
}) {
  return Image.network(
    path,
    width: width,
    height: height,
    fit: BoxFit.cover,
    errorBuilder: (_, _, _) => fallback,
  );
}
