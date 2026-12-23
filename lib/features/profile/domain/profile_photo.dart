import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Matches `photoUrls` in firestore.rules and the reveal function.
const maximumProfilePhotos = 6;

/// Matches storage.rules and getRevealedPhoto in functions/reveal.js.
const maximumPhotoBytes = 2 * 1024 * 1024;

class PhotoFailure implements Exception {
  const PhotoFailure(this.code);
  final String code;
}

abstract interface class ProfilePhotoRepository {
  /// Stores an already prepared JPEG and appends it to the member's profile.
  Future<void> add(String uid, Uint8List jpeg);
  Future<void> remove(String uid, String reference);
  Future<Uint8List> load(String uid, String reference);
}

/// Re-encodes a picked photo as a bounded JPEG. All metadata is dropped because
/// the original file can carry the GPS position where it was taken, and the
/// bytes are later shown to another member.
Uint8List prepareProfilePhoto(Uint8List source) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(source);
  } catch (_) {
    throw const PhotoFailure('unsupported');
  }
  if (decoded == null) throw const PhotoFailure('unsupported');
  // Apply the rotation stored in the metadata before discarding it.
  var image = img.bakeOrientation(decoded);
  const longest = 1600;
  if (image.width > longest || image.height > longest) {
    image = image.width >= image.height
        ? img.copyResize(image,
            width: longest, interpolation: img.Interpolation.average)
        : img.copyResize(image,
            height: longest, interpolation: img.Interpolation.average);
  }
  // Drawing on a fresh canvas leaves EXIF, ICC and text chunks behind and
  // flattens transparency, which JPEG cannot store.
  final clean = img.Image(width: image.width, height: image.height)
    ..clear(img.ColorRgb8(255, 255, 255));
  img.compositeImage(clean, image);
  for (final quality in const [85, 70, 50]) {
    final jpeg = img.encodeJpg(clean, quality: quality);
    if (jpeg.length <= maximumPhotoBytes) return jpeg;
  }
  throw const PhotoFailure('tooLarge');
}
