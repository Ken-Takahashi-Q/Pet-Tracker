export 'lazy_photo_support.dart'
    show
        CroppedPhotoBox,
        StoragePhotoResolver,
        clearDecodedPhotoMemoryCaches,
        computeDecodeCacheWidth,
        configureStoragePhotoResolver,
        decodeCachedDataUrlBytes,
        resetPhotoImageCachesForTest,
        resolveStoragePhoto;
export 'pet_photo_image_stub.dart'
    if (dart.library.io) 'pet_photo_image_io.dart';
