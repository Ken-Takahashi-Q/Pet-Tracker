import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import 'glass_surface.dart';

/// Computes the square source crop rectangle in original image pixel coordinates
/// given the [InteractiveViewer] transform and [viewportSize].
Rect computeCropSourceRect({
  required double imageWidth,
  required double imageHeight,
  required double viewportSize,
  required double scale,
  required double translateX,
  required double translateY,
}) {
  final safeW = math.max(1.0, imageWidth);
  final safeH = math.max(1.0, imageHeight);
  final safeViewport = math.max(1.0, viewportSize);
  final baseScale = math.max(safeViewport / safeW, safeViewport / safeH);
  final effectiveScale = math.max(0.0001, scale * baseScale);
  final double srcSize = (safeViewport / effectiveScale).clamp(
    1.0,
    math.min(safeW, safeH),
  ).toDouble();
  final double srcLeft = (-translateX / effectiveScale).clamp(
    0.0,
    math.max(0.0, safeW - srcSize),
  ).toDouble();
  final double srcTop = (-translateY / effectiveScale).clamp(
    0.0,
    math.max(0.0, safeH - srcSize),
  ).toDouble();
  return Rect.fromLTWH(srcLeft, srcTop, srcSize, srcSize);
}

/// Opens a pure-Flutter circular/square photo cropper dialog and returns a
/// cropped `data:image/png;base64,...` URL, or `null` if cancelled.
Future<String?> showPetPhotoCropper(
  BuildContext context, {
  required Uint8List imageBytes,
  int outputSize = 384,
}) {
  return showDialog<String>(
    context: context,
    barrierColor: AppColors.ink.withValues(alpha: 0.48),
    builder: (context) => _PetPhotoCropperDialog(
      imageBytes: imageBytes,
      outputSize: outputSize,
    ),
  );
}

class _PetPhotoCropperDialog extends ConsumerStatefulWidget {
  const _PetPhotoCropperDialog({
    required this.imageBytes,
    required this.outputSize,
  });

  final Uint8List imageBytes;
  final int outputSize;

  @override
  ConsumerState<_PetPhotoCropperDialog> createState() =>
      _PetPhotoCropperDialogState();
}

class _PetPhotoCropperDialogState
    extends ConsumerState<_PetPhotoCropperDialog> {
  final TransformationController _transformController =
      TransformationController();

  ui.Image? _image;
  bool _decodeFailed = false;
  bool _encoding = false;
  double _scale = 1.0;
  double? _initializedViewport;

  @override
  void initState() {
    super.initState();
    _decodeImage();
  }

  Future<void> _decodeImage() async {
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(widget.imageBytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _image = frame.image;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _decodeFailed = true);
      }
    } finally {
      codec?.dispose();
    }
  }

  @override
  void dispose() {
    _transformController.dispose();
    _image?.dispose();
    super.dispose();
  }

  (double, double) _childDimensions(ui.Image image, double viewportSize) {
    final w = image.width.toDouble();
    final h = image.height.toDouble();
    final baseScale = math.max(viewportSize / w, viewportSize / h);
    return (w * baseScale, h * baseScale);
  }

  Matrix4 _buildTransformMatrix(double scale, double tx, double ty) {
    return Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 3, ty);
  }

  void _resetTransform(double viewportSize) {
    final image = _image;
    if (image == null) return;
    final (childW, childH) = _childDimensions(image, viewportSize);
    final tx = (viewportSize - childW) / 2;
    final ty = (viewportSize - childH) / 2;
    _transformController.value = _buildTransformMatrix(1.0, tx, ty);
    _scale = 1.0;
    _initializedViewport = viewportSize;
  }

  void _setZoomCentered(double newScale, double viewportSize) {
    final image = _image;
    if (image == null) return;
    final clampedScale = newScale.clamp(1.0, 4.0);
    final (childW, childH) = _childDimensions(image, viewportSize);

    final current = _transformController.value;
    final oldScale = current.getMaxScaleOnAxis().clamp(1.0, 4.0);
    final oldTx = current.storage[12];
    final oldTy = current.storage[13];

    final cx = (viewportSize / 2 - oldTx) / oldScale;
    final cy = (viewportSize / 2 - oldTy) / oldScale;

    final minTx = math.min(0.0, viewportSize - childW * clampedScale);
    final minTy = math.min(0.0, viewportSize - childH * clampedScale);
    final tx = (viewportSize / 2 - cx * clampedScale).clamp(minTx, 0.0);
    final ty = (viewportSize / 2 - cy * clampedScale).clamp(minTy, 0.0);

    _transformController.value = _buildTransformMatrix(clampedScale, tx, ty);
    setState(() => _scale = clampedScale);
  }

  Future<void> _applyCrop() async {
    final image = _image;
    final viewportSize = _initializedViewport;
    if (image == null || viewportSize == null || _encoding) return;

    setState(() => _encoding = true);
    try {
      final m = _transformController.value;
      final scale = m.getMaxScaleOnAxis().clamp(1.0, 4.0);
      final tx = m.storage[12];
      final ty = m.storage[13];

      final srcRect = computeCropSourceRect(
        imageWidth: image.width.toDouble(),
        imageHeight: image.height.toDouble(),
        viewportSize: viewportSize,
        scale: scale,
        translateX: tx,
        translateY: ty,
      );

      final outSize = widget.outputSize;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImageRect(
        image,
        srcRect,
        Rect.fromLTWH(0, 0, outSize.toDouble(), outSize.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );

      final picture = recorder.endRecording();
      final cropped = await picture.toImage(outSize, outSize);
      picture.dispose();

      final byteData = await cropped.toByteData(format: ui.ImageByteFormat.png);
      cropped.dispose();

      if (!mounted) return;
      if (byteData == null) {
        setState(() => _encoding = false);
        return;
      }

      final dataUrl =
          'data:image/png;base64,${base64Encode(byteData.buffer.asUint8List())}';
      Navigator.of(context).pop(dataUrl);
    } catch (_) {
      if (mounted) {
        setState(() => _encoding = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: GlassSurface(
          borderRadius: 28,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                s.cropPhotoTitle,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: onSurface,
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final viewportSize = math.min(280.0, constraints.maxWidth);
                  final image = _image;
                  if (image != null && _initializedViewport != viewportSize) {
                    final (childW, childH) =
                        _childDimensions(image, viewportSize);
                    final tx = (viewportSize - childW) / 2;
                    final ty = (viewportSize - childH) / 2;
                    _transformController.value =
                        _buildTransformMatrix(1.0, tx, ty);
                    _scale = 1.0;
                    _initializedViewport = viewportSize;
                  }

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: viewportSize,
                        height: viewportSize,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: _decodeFailed
                              ? ColoredBox(
                                  color: theme
                                      .colorScheme.surfaceContainerHighest,
                                  child: const Center(
                                    child: Icon(
                                      Icons.broken_image_outlined,
                                      size: 40,
                                    ),
                                  ),
                                )
                              : image == null
                                  ? const Center(
                                      child: CircularProgressIndicator(),
                                    )
                                  : Builder(
                                      builder: (context) {
                                        final (childW, childH) =
                                            _childDimensions(
                                          image,
                                          viewportSize,
                                        );
                                        return Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            InteractiveViewer(
                                              constrained: false,
                                              minScale: 1.0,
                                              maxScale: 4.0,
                                              boundaryMargin: EdgeInsets.zero,
                                              transformationController:
                                                  _transformController,
                                              onInteractionUpdate: (_) {
                                                final currentScale =
                                                    _transformController.value
                                                        .getMaxScaleOnAxis()
                                                        .clamp(1.0, 4.0);
                                                if ((currentScale - _scale)
                                                        .abs() >
                                                    0.005) {
                                                  setState(
                                                    () => _scale = currentScale,
                                                  );
                                                }
                                              },
                                              child: SizedBox(
                                                width: childW,
                                                height: childH,
                                                child: RawImage(
                                                  image: image,
                                                  fit: BoxFit.fill,
                                                ),
                                              ),
                                            ),
                                            const IgnorePointer(
                                              child: CustomPaint(
                                                painter: _CropOverlayPainter(),
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        s.cropPhotoHint,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: subtextColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.zoom_out_rounded,
                            size: 18,
                            color: subtextColor,
                          ),
                          Expanded(
                            child: Slider(
                              min: 1.0,
                              max: 4.0,
                              value: _scale.clamp(1.0, 4.0),
                              onChanged: image == null
                                  ? null
                                  : (value) =>
                                      _setZoomCentered(value, viewportSize),
                            ),
                          ),
                          Icon(
                            Icons.zoom_in_rounded,
                            size: 18,
                            color: subtextColor,
                          ),
                          const SizedBox(width: 4),
                          TextButton(
                            onPressed: image == null
                                ? null
                                : () => setState(
                                      () => _resetTransform(viewportSize),
                                    ),
                            child: Text(s.cropPhotoReset),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _encoding
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text(s.cancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed:
                          _image == null || _encoding ? null : _applyCrop,
                      child: _encoding
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(s.cropPhotoApply),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  const _CropOverlayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final diameter = math.min(size.width, size.height);
    final circleRect = Rect.fromCenter(
      center: rect.center,
      width: diameter,
      height: diameter,
    );

    final dimPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect)
      ..addOval(circleRect);

    canvas.drawPath(
      dimPath,
      Paint()..color = Colors.black.withValues(alpha: 0.52),
    );

    // Subtle rule-of-thirds guides clipped inside the circular avatar frame.
    canvas.save();
    canvas.clipPath(Path()..addOval(circleRect));
    final guidePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..strokeWidth = 0.8;
    for (final fraction in const [1 / 3, 2 / 3]) {
      final x = circleRect.left + circleRect.width * fraction;
      final y = circleRect.top + circleRect.height * fraction;
      canvas.drawLine(
        Offset(x, circleRect.top),
        Offset(x, circleRect.bottom),
        guidePaint,
      );
      canvas.drawLine(
        Offset(circleRect.left, y),
        Offset(circleRect.right, y),
        guidePaint,
      );
    }
    canvas.restore();

    canvas.drawOval(
      circleRect.deflate(1.0),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) => false;
}
