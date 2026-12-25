import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Fragment suffix attached to photo references to store non-destructive crop
/// metadata while preserving the full uncropped image.
const String kPhotoCropFragmentPrefix = '#crop=';

/// Normalized crop rectangle in `[0.0, 1.0]` image coordinates.
class NormalizedCropRect {
  const NormalizedCropRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;

  /// Creates a clamped [NormalizedCropRect] from pixel coordinates.
  factory NormalizedCropRect.fromPixelRect({
    required Rect srcRect,
    required double imageWidth,
    required double imageHeight,
  }) {
    final safeW = math.max(1.0, imageWidth);
    final safeH = math.max(1.0, imageHeight);
    final w = (srcRect.width / safeW).clamp(0.01, 1.0).toDouble();
    final h = (srcRect.height / safeH).clamp(0.01, 1.0).toDouble();
    final l = (srcRect.left / safeW).clamp(0.0, 1.0 - w).toDouble();
    final t = (srcRect.top / safeH).clamp(0.0, 1.0 - h).toDouble();
    return NormalizedCropRect(left: l, top: t, width: w, height: h);
  }

  /// Alignment used with `Align(widthFactor: width, heightFactor: height)` to
  /// position the cropped window inside its box.
  Alignment get alignment {
    final maxX = 1.0 - width;
    final maxY = 1.0 - height;
    final ax = maxX <= 0.0001 ? 0.0 : (left / maxX) * 2.0 - 1.0;
    final ay = maxY <= 0.0001 ? 0.0 : (top / maxY) * 2.0 - 1.0;
    return Alignment(ax.clamp(-1.0, 1.0), ay.clamp(-1.0, 1.0));
  }

  /// Encodes as compact `l,t,w,h` string with 4 decimal places.
  String encode() =>
      '${left.toStringAsFixed(4)},${top.toStringAsFixed(4)},'
      '${width.toStringAsFixed(4)},${height.toStringAsFixed(4)}';

  /// Parses an encoded `l,t,w,h` string, or returns `null` if invalid.
  static NormalizedCropRect? tryParse(String raw) {
    final parts = raw.split(',');
    if (parts.length != 4) return null;
    final l = double.tryParse(parts[0]);
    final t = double.tryParse(parts[1]);
    final w = double.tryParse(parts[2]);
    final h = double.tryParse(parts[3]);
    if (l == null || t == null || w == null || h == null) return null;
    if (!l.isFinite || !t.isFinite || !w.isFinite || !h.isFinite) return null;
    if (w <= 0 || h <= 0 || w > 1.001 || h > 1.001) return null;
    final cw = w.clamp(0.01, 1.0).toDouble();
    final ch = h.clamp(0.01, 1.0).toDouble();
    final cl = l.clamp(0.0, 1.0 - cw).toDouble();
    final ct = t.clamp(0.0, 1.0 - ch).toDouble();
    return NormalizedCropRect(left: cl, top: ct, width: cw, height: ch);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NormalizedCropRect &&
        (left - other.left).abs() < 0.0005 &&
        (top - other.top).abs() < 0.0005 &&
        (width - other.width).abs() < 0.0005 &&
        (height - other.height).abs() < 0.0005;
  }

  @override
  int get hashCode => Object.hash(
    (left * 10000).round(),
    (top * 10000).round(),
    (width * 10000).round(),
    (height * 10000).round(),
  );
}

/// Removes any trailing `#crop=...` metadata fragment from [ref].
String stripPhotoCropFragment(String ref) {
  final idx = ref.indexOf(kPhotoCropFragmentPrefix);
  if (idx < 0) return ref;
  return ref.substring(0, idx);
}

/// Extracts the raw `#crop=...` fragment (including prefix) if present.
String? extractRawPhotoCropFragment(String ref) {
  final idx = ref.indexOf(kPhotoCropFragmentPrefix);
  if (idx < 0) return null;
  final raw = ref.substring(idx);
  return parsePhotoCropFragment(raw) != null ? raw : null;
}

/// Parses the [NormalizedCropRect] from [ref]'s `#crop=` fragment, or `null`.
NormalizedCropRect? parsePhotoCropFragment(String ref) {
  final idx = ref.indexOf(kPhotoCropFragmentPrefix);
  if (idx < 0) return null;
  final encoded = ref.substring(idx + kPhotoCropFragmentPrefix.length);
  return NormalizedCropRect.tryParse(encoded);
}

/// Returns [ref] with its `#crop=` fragment replaced by [crop] (or removed if
/// [crop] is `null`).
String withPhotoCropFragment(String ref, NormalizedCropRect? crop) {
  final base = stripPhotoCropFragment(ref);
  if (crop == null) return base;
  return '$base$kPhotoCropFragmentPrefix${crop.encode()}';
}
