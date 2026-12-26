import 'dart:collection';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'photo_crop_ref.dart';

/// Resolves a `storage:<path>` reference by checking local device storage first
/// and downloading from Firebase Storage only when absent locally.
typedef StoragePhotoResolver =
    Future<String?> Function(String storagePath, {String? eventId});

const int _maxDecodedCacheEntries = 64;
const String _storageScheme = 'storage:';

final LinkedHashMap<String, Uint8List> _decodedDataUrlCache =
    LinkedHashMap<String, Uint8List>();
final Map<String, String> _resolvedStorageDataUrlCache = <String, String>{};
final Map<String, Future<String?>> _inFlightStorageDownloads =
    <String, Future<String?>>{};

StoragePhotoResolver? _storagePhotoResolver;

/// Registers the active [StoragePhotoResolver] used by lazy photo widgets.
void configureStoragePhotoResolver(StoragePhotoResolver? resolver) {
  _storagePhotoResolver = resolver;
}

/// Clears decoded photo memory caches on sign-out without detaching the
/// active storage resolver or cancelling in-flight downloads.
void clearDecodedPhotoMemoryCaches() {
  _decodedDataUrlCache.clear();
  _resolvedStorageDataUrlCache.clear();
}

/// Clears in-memory photo caches (useful in tests and on sign-out).
void resetPhotoImageCachesForTest() {
  _decodedDataUrlCache.clear();
  _resolvedStorageDataUrlCache.clear();
  _inFlightStorageDownloads.clear();
  _storagePhotoResolver = null;
}

/// Decodes a `data:` URL once and keeps its raw bytes in a bounded LRU cache.
Uint8List? decodeCachedDataUrlBytes(String dataUrl) {
  final base = stripPhotoCropFragment(dataUrl);
  final existing = _decodedDataUrlCache.remove(base);
  if (existing != null) {
    _decodedDataUrlCache[base] = existing;
    return existing;
  }
  try {
    final bytes = UriData.parse(base).contentAsBytes();
    _decodedDataUrlCache[base] = bytes;
    while (_decodedDataUrlCache.length > _maxDecodedCacheEntries) {
      _decodedDataUrlCache.remove(_decodedDataUrlCache.keys.first);
    }
    return bytes;
  } catch (_) {
    return null;
  }
}

/// Returns the cached `data:` URL for a `storage:` ref if already resolved.
String? getCachedStorageDataUrl(String storageRef) {
  final base = stripPhotoCropFragment(storageRef);
  final path = base.startsWith(_storageScheme)
      ? base.substring(_storageScheme.length)
      : base;
  return _resolvedStorageDataUrlCache[path];
}

/// Deduplicated on-demand resolver for `storage:<path>` references.
Future<String?> resolveStoragePhoto(String storageRef, {String? eventId}) {
  final base = stripPhotoCropFragment(storageRef);
  final path = base.startsWith(_storageScheme)
      ? base.substring(_storageScheme.length)
      : base;
  final cached = _resolvedStorageDataUrlCache[path];
  if (cached != null) return Future<String?>.value(cached);

  final inFlight = _inFlightStorageDownloads[path];
  if (inFlight != null) return inFlight;

  final resolver = _storagePhotoResolver;
  if (resolver == null) return Future<String?>.value(null);

  final future = resolver(path, eventId: eventId)
      .then((resolved) {
        if (resolved != null && resolved.isNotEmpty) {
          _resolvedStorageDataUrlCache[path] = resolved;
          // Warm decoded byte cache immediately so the rebuild doesn't re-decode.
          if (resolved.toLowerCase().startsWith('data:')) {
            decodeCachedDataUrlBytes(resolved);
          }
        }
        return resolved;
      })
      .whenComplete(() {
        _inFlightStorageDownloads.remove(path);
      });
  _inFlightStorageDownloads[path] = future;
  return future;
}

/// Computes a bounded pixel decode width for [Image.memory]/[Image.file].
/// When [crop] is provided, scales the target width so the cropped sub-region
/// still renders sharply without decoding the entire source at excessive size.
int? computeDecodeCacheWidth(
  BuildContext context,
  double logicalWidth, {
  NormalizedCropRect? crop,
}) {
  if (!logicalWidth.isFinite || logicalWidth <= 0) return null;
  final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
  final effectiveLogical = (crop != null && crop.width > 0.05)
      ? logicalWidth / crop.width
      : logicalWidth;
  final px = (effectiveLogical * dpr).round();
  return px.clamp(64, 1600);
}

/// Non-destructively displays only [crop] portion of [child] filled into
/// [width] × [height].
class CroppedPhotoBox extends StatelessWidget {
  const CroppedPhotoBox({
    super.key,
    required this.crop,
    required this.width,
    required this.height,
    required this.child,
  });

  final NormalizedCropRect crop;
  final double width;
  final double? height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: ClipRect(
            child: Align(
              alignment: crop.alignment,
              widthFactor: crop.width,
              heightFactor: crop.height,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Lazily resolves a `storage:<path>` reference only when mounted on screen.
class LazyStoragePhotoImage extends StatefulWidget {
  const LazyStoragePhotoImage({
    super.key,
    required this.storageRef,
    this.eventId,
    required this.width,
    this.height,
    required this.fit,
    this.crop,
    required this.fallback,
    this.nonDataUrlBuilder,
  });

  final String storageRef;
  final String? eventId;
  final double width;
  final double? height;
  final BoxFit fit;
  final NormalizedCropRect? crop;
  final Widget fallback;
  final Widget Function(BuildContext context, String resolvedRef)?
  nonDataUrlBuilder;

  @override
  State<LazyStoragePhotoImage> createState() => _LazyStoragePhotoImageState();
}

class _LazyStoragePhotoImageState extends State<LazyStoragePhotoImage> {
  String? _resolvedDataUrl;

  @override
  void initState() {
    super.initState();
    _kickOffResolve();
  }

  @override
  void didUpdateWidget(covariant LazyStoragePhotoImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (stripPhotoCropFragment(oldWidget.storageRef) !=
        stripPhotoCropFragment(widget.storageRef)) {
      _resolvedDataUrl = null;
      _kickOffResolve();
    }
  }

  void _kickOffResolve() {
    final cached = getCachedStorageDataUrl(widget.storageRef);
    if (cached != null) {
      _resolvedDataUrl = cached;
      return;
    }
    resolveStoragePhoto(widget.storageRef, eventId: widget.eventId).then((url) {
      if (!mounted || url == null || url.isEmpty) return;
      setState(() => _resolvedDataUrl = url);
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = _resolvedDataUrl ?? getCachedStorageDataUrl(widget.storageRef);
    if (url == null || url.isEmpty) return widget.fallback;

    if (!url.toLowerCase().startsWith('data:')) {
      final builder = widget.nonDataUrlBuilder;
      if (builder != null) return builder(context, url);
      return widget.fallback;
    }

    final bytes = decodeCachedDataUrlBytes(url);
    if (bytes == null) return widget.fallback;

    final crop = widget.crop;
    if (crop != null) {
      return CroppedPhotoBox(
        crop: crop,
        width: widget.width,
        height: widget.height,
        child: Image.memory(
          bytes,
          fit: BoxFit.fill,
          cacheWidth: computeDecodeCacheWidth(
            context,
            widget.width,
            crop: crop,
          ),
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => widget.fallback,
        ),
      );
    }

    final cacheWidth = computeDecodeCacheWidth(context, widget.width);
    return Image.memory(
      bytes,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => widget.fallback,
    );
  }
}
