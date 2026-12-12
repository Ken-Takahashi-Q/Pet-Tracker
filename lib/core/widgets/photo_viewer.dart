import 'package:material_ui/material_ui.dart';

import 'pet_photo_image.dart';

/// Full-screen, pinch-to-zoom viewer fitted to screen width. Tap anywhere or the X to close.
Future<void> showPhotoViewer(BuildContext context, String photoRef) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.9),
    builder: (dialogContext) {
      final size = MediaQuery.of(dialogContext).size;
      return Dialog.fullscreen(
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(dialogContext).pop(),
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Center(
                    child: SizedBox(
                      width: size.width,
                      child: buildPetPhotoImage(
                        photoRef,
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
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
