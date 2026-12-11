import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// Where a picked image comes from.
enum ImageOrigin {
  /// Take a new photo with the camera.
  camera,

  /// Choose an existing photo.
  gallery,
}

/// An image chosen by the user, already compressed.
class PickedImage {
  /// Creates a picked image.
  const PickedImage({required this.bytes, required this.mimeType});

  /// Encoded image data.
  final Uint8List bytes;

  /// `image/jpeg` or `image/png`.
  final String mimeType;
}

/// Camera and photo picker, behind an interface for tests.
abstract interface class ImageGateway {
  /// Largest image accepted, in bytes (matches the database constraint).
  static const int maxBytes = 2 * 1024 * 1024;

  /// Lets the user take or choose a photo; `null` when cancelled.
  ///
  /// Throws [ImageTooLargeException] when the result is above [maxBytes].
  Future<PickedImage?> pick(ImageOrigin origin);
}

/// Thrown by [ImageGateway.pick] for images above [ImageGateway.maxBytes].
class ImageTooLargeException implements Exception {
  /// Creates the exception.
  const ImageTooLargeException();
}

/// [ImageGateway] on `image_picker`: photos are downscaled to 1600 px and
/// re-encoded as JPEG at quality 70 before they reach the app.
class PlatformImageGateway implements ImageGateway {
  /// Creates the gateway.
  PlatformImageGateway([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<PickedImage?> pick(ImageOrigin origin) async {
    final file = await _picker.pickImage(
      source: origin == ImageOrigin.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 70,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    if (bytes.length > ImageGateway.maxBytes) {
      throw const ImageTooLargeException();
    }
    final isPng =
        bytes.length > 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    return PickedImage(
      bytes: bytes,
      mimeType: isPng ? 'image/png' : 'image/jpeg',
    );
  }
}

/// Camera and photo picker. Overridden with a fake in tests.
final imageGatewayProvider = Provider<ImageGateway>(
  (ref) => PlatformImageGateway(),
);
