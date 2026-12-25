import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_tracker/core/widgets/breed_picker_field.dart';
import 'package:pet_tracker/core/widgets/event_photo_encoder.dart';
import 'package:pet_tracker/core/widgets/pet_avatar_art.dart';
import 'package:pet_tracker/core/widgets/pet_photo_cropper.dart';
import 'package:pet_tracker/core/widgets/pet_photo_image.dart';
import 'package:pet_tracker/core/widgets/photo_crop_ref.dart';
import 'package:pet_tracker/data/remote/media_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('computeCropSourceRect handles centered landscape, zoomed, and portrait crops', () {
    // Landscape 400x200 into 200x200 viewport: baseScale = 1.0, childW = 400, childH = 200.
    // Centered initial translateX = (200 - 400) / 2 = -100, translateY = 0.
    final landscape = computeCropSourceRect(
      imageWidth: 400,
      imageHeight: 200,
      viewportSize: 200,
      scale: 1.0,
      translateX: -100,
      translateY: 0,
    );
    expect(landscape.left, closeTo(100, 0.01));
    expect(landscape.top, closeTo(0, 0.01));
    expect(landscape.width, closeTo(200, 0.01));
    expect(landscape.height, closeTo(200, 0.01));

    // Zoomed 2.0x centered: effectiveScale = 2.0, child scaled 800x400,
    // centered translateX = (200 - 800)/2 = -300, translateY = (200 - 400)/2 = -100.
    final zoomed = computeCropSourceRect(
      imageWidth: 400,
      imageHeight: 200,
      viewportSize: 200,
      scale: 2.0,
      translateX: -300,
      translateY: -100,
    );
    expect(zoomed.left, closeTo(150, 0.01));
    expect(zoomed.top, closeTo(50, 0.01));
    expect(zoomed.width, closeTo(100, 0.01));
    expect(zoomed.height, closeTo(100, 0.01));

    // Portrait 200x400 into 200x200 viewport: baseScale = 1.0, childW = 200, childH = 400.
    // Centered initial translateX = 0, translateY = -100.
    final portrait = computeCropSourceRect(
      imageWidth: 200,
      imageHeight: 400,
      viewportSize: 200,
      scale: 1.0,
      translateX: 0,
      translateY: -100,
    );
    expect(portrait.left, closeTo(0, 0.01));
    expect(portrait.top, closeTo(100, 0.01));
    expect(portrait.width, closeTo(200, 0.01));
    expect(portrait.height, closeTo(200, 0.01));
  });

  testWidgets(
    'showPetPhotoCropper crops image into PNG data URL and PetAvatarArt renders it',
    (tester) async {
      final samplePngBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC',
      );
      String? croppedResult;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      croppedResult = await showPetPhotoCropper(
                        context,
                        imageBytes: samplePngBytes,
                        outputSize: 64,
                      );
                    },
                    child: const Text('Open cropper'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open cropper'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Crop photo'), findsOneWidget);
      expect(find.text('Use photo'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);

      await tester.tap(find.text('Use photo'));
      await tester.pump();
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        while (croppedResult == null && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      });
      await tester.pumpAndSettle();

      expect(croppedResult, isNotNull);
      expect(croppedResult, startsWith('data:image/png;base64,'));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: PetAvatarArt(
                species: 'dog',
                photoRef: croppedResult,
                size: 64,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  test('readPetPhotoBytes decodes inline data URLs', () async {
    const sampleB64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC';
    final decoded = await readPetPhotoBytes('data:image/png;base64,$sampleB64');
    expect(decoded, isNotNull);
    expect(decoded, equals(base64Decode(sampleB64)));
    expect(await readPetPhotoBytes(''), isNull);
  });

  testWidgets(
    'BreedPickerField(isThai: true) displays translated breed while storing English',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: BreedPickerField(
                controller: controller,
                species: 'dog',
                isThai: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open dropdown by tapping the arrow button.
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
      await tester.pumpAndSettle();

      expect(find.text('โกลเด้น รีทรีฟเวอร์'), findsOneWidget);
      await tester.tap(find.text('โกลเด้น รีทรีฟเวอร์'));
      await tester.pumpAndSettle();

      expect(controller.text, 'Golden Retriever');
      expect(find.text('โกลเด้น รีทรีฟเวอร์'), findsOneWidget);
    },
  );

  test(
    'encodeEventPhotoDataUrl encodes PNG/JPEG bytes into a syncable data URL',
    () async {
      final pngBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
      );
      final url = await encodeEventPhotoDataUrl(pngBytes);
      expect(url, isNotNull);
      expect(url, startsWith('data:image/png;base64,'));
      expect(await readPetPhotoBytes(url!), equals(pngBytes));

      expect(await encodeEventPhotoDataUrl(pngBytes.sublist(0, 0)), isNull);
    },
  );

  test(
    'computeCropSourceRectForViewport handles 1.75:1 Milestone crops on square, wide, and zoomed images',
    () {
      // Square 800x800 into 350x200 viewport:
      // baseScale = max(350/800, 200/800) = 0.4375 -> child = 350x350.
      // Centered translateY = (200 - 350) / 2 = -75, translateX = 0.
      final square = computeCropSourceRectForViewport(
        imageWidth: 800,
        imageHeight: 800,
        viewportWidth: 350,
        viewportHeight: 200,
        scale: 1.0,
        translateX: 0,
        translateY: -75,
      );
      expect(square.left, closeTo(0, 0.01));
      expect(square.top, closeTo(171.43, 0.05));
      expect(square.width, closeTo(800, 0.01));
      expect(square.height, closeTo(457.14, 0.05));

      // Wide 1200x400 into 350x200 viewport:
      // baseScale = max(350/1200, 200/400) = 0.5 -> child = 600x200.
      // Centered translateX = (350 - 600) / 2 = -125, translateY = 0.
      final wide = computeCropSourceRectForViewport(
        imageWidth: 1200,
        imageHeight: 400,
        viewportWidth: 350,
        viewportHeight: 200,
        scale: 1.0,
        translateX: -125,
        translateY: 0,
      );
      expect(wide.left, closeTo(250, 0.01));
      expect(wide.top, closeTo(0, 0.01));
      expect(wide.width, closeTo(700, 0.01));
      expect(wide.height, closeTo(400, 0.01));

      // Zoomed 2.0x centered on wide 1200x400:
      // effectiveScale = 1.0 -> child = 1200x400.
      // Centered translateX = (350 - 1200) / 2 = -425, translateY = (200 - 400) / 2 = -100.
      final zoomed = computeCropSourceRectForViewport(
        imageWidth: 1200,
        imageHeight: 400,
        viewportWidth: 350,
        viewportHeight: 200,
        scale: 2.0,
        translateX: -425,
        translateY: -100,
      );
      expect(zoomed.left, closeTo(425, 0.01));
      expect(zoomed.top, closeTo(100, 0.01));
      expect(zoomed.width, closeTo(350, 0.01));
      expect(zoomed.height, closeTo(200, 0.01));
    },
  );

  testWidgets(
    'showPetPhotoCropper outputs 140x80 PNG for 1.75:1 Milestone rectangular crop',
    (tester) async {
      final samplePngBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC',
      );
      String? croppedResult;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      croppedResult = await showPetPhotoCropper(
                        context,
                        imageBytes: samplePngBytes,
                        outputSize: 140,
                        aspectRatio: kMilestoneHeroAspectRatio,
                        circularOverlay: false,
                        hintText: 'Frame for Timeline',
                      );
                    },
                    child: const Text('Open milestone cropper'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open milestone cropper'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Frame for Timeline'), findsOneWidget);
      await tester.tap(find.text('Use photo'));
      await tester.pump();
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        while (croppedResult == null && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      });
      await tester.pumpAndSettle();

      expect(croppedResult, startsWith('data:image/png;base64,'));
      final decodedBytes = await readPetPhotoBytes(croppedResult!);
      expect(decodedBytes, isNotNull);

      final dimensions = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(decodedBytes!);
        final frame = await codec.getNextFrame();
        final size = (frame.image.width, frame.image.height);
        frame.image.dispose();
        codec.dispose();
        return size;
      });
      expect(dimensions, (140, 80));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  test('NormalizedCropRect and MediaStore.canonical preserve #crop= metadata', () {
    const sampleUrl =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC';
    final crop = NormalizedCropRect.fromPixelRect(
      srcRect: const Rect.fromLTWH(100, 50, 400, 200),
      imageWidth: 800,
      imageHeight: 400,
    );
    expect(crop.left, closeTo(0.125, 0.001));
    expect(crop.top, closeTo(0.125, 0.001));
    expect(crop.width, closeTo(0.5, 0.001));
    expect(crop.height, closeTo(0.5, 0.001));

    final tagged = withPhotoCropFragment(sampleUrl, crop);
    expect(stripPhotoCropFragment(tagged), sampleUrl);
    expect(parsePhotoCropFragment(tagged), crop);
    expect(withPhotoCropFragment(tagged, null), sampleUrl);

    // MediaStore.canonical includes crop fragment so crop edits trigger sync.
    expect(
      MediaStore.canonical(tagged),
      isNot(MediaStore.canonical(sampleUrl)),
    );
    expect(
      MediaStore.canonical(tagged),
      endsWith('#crop=${crop.encode()}'),
    );
  });

  testWidgets(
    'showMilestoneCropSelector returns NormalizedCropRect without re-encoding image',
    (tester) async {
      final samplePngBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC',
      );
      NormalizedCropRect? result;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    result = await showMilestoneCropSelector(
                      context,
                      imageBytes: samplePngBytes,
                      hintText: 'Frame for Timeline',
                    );
                  },
                  child: const Text('Select crop'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Select crop'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Use photo'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.width, closeTo(1.0, 0.01));
      expect(result!.height, closeTo(1.0 / kMilestoneHeroAspectRatio, 0.01));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}
