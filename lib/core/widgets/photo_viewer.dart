import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'pet_photo_image.dart';

/// Decodes a stored [Event.mediaRef] value into 0..N photo references.
/// Supports both legacy single-photo strings and JSON string arrays.
List<String> decodeEventMediaRefs(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return const <String>[];
  if (trimmed.startsWith('[')) {
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is List) {
        return [
          for (final item in decoded)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ];
      }
    } catch (_) {
      // Fall back to treating raw as a single photo reference.
    }
  }
  return <String>[trimmed];
}

/// Encodes 0..N photo references into a single [Event.mediaRef] string.
/// Preserves single-photo plain string format for backwards compatibility.
String? encodeEventMediaRefs(List<String> refs) {
  final cleaned = [
    for (final r in refs)
      if (r.trim().isNotEmpty) r.trim(),
  ];
  if (cleaned.isEmpty) return null;
  if (cleaned.length == 1) return cleaned.first;
  return jsonEncode(cleaned);
}

/// Full-screen, pinch-to-zoom viewer fitted to screen width. Tap anywhere or the X to close.
Future<void> showPhotoViewer(BuildContext context, String photoRef) {
  final refs = decodeEventMediaRefs(photoRef);
  if (refs.isEmpty) return Future<void>.value();
  return showPhotoGalleryViewer(context, refs);
}

/// Full-screen swipeable pinch-to-zoom gallery viewer for 1..N event photos.
Future<void> showPhotoGalleryViewer(
  BuildContext context,
  List<String> photoRefs, {
  int initialIndex = 0,
}) {
  if (photoRefs.isEmpty) return Future<void>.value();
  final safeIndex = initialIndex.clamp(0, photoRefs.length - 1);
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.92),
    builder: (dialogContext) => _PhotoGalleryDialog(
      photoRefs: photoRefs,
      initialIndex: safeIndex,
    ),
  );
}

class _PhotoGalleryDialog extends StatefulWidget {
  const _PhotoGalleryDialog({
    required this.photoRefs,
    required this.initialIndex,
  });

  final List<String> photoRefs;
  final int initialIndex;

  @override
  State<_PhotoGalleryDialog> createState() => _PhotoGalleryDialogState();
}

class _PhotoGalleryDialogState extends State<_PhotoGalleryDialog> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _currentIndex = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: Stack(
        children: [
          Positioned.fill(
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.photoRefs.length,
              onPageChanged: (index) => setState(() => _currentIndex = index),
              itemBuilder: (context, index) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).pop(),
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Center(
                    child: SizedBox(
                      width: size.width,
                      child: buildPetPhotoImage(
                        widget.photoRefs[index],
                        width: size.width,
                        fit: BoxFit.fitWidth,
                        fallback: const Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white70,
                          size: 48,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (widget.photoRefs.length > 1)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '${_currentIndex + 1} / ${widget.photoRefs.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
