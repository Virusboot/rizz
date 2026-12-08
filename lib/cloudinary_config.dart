import 'dart:typed_data';

/// Free-tier Cloudinary configuration for image uploads (profile photos,
/// chat media, and verification selfies) without Firebase Blaze Storage.
///
/// Setup (free, no credit card required):
/// 1. Create a free account at https://cloudinary.com
/// 2. Copy your Cloud Name from the Dashboard.
/// 3. Go to Settings -> Upload -> Upload presets -> Add upload preset:
///    - Signing Mode: Unsigned
///    - Folder (optional): hookin
/// 4. Paste your Cloud Name and Upload Preset below (or pass via --dart-define).
class CloudinaryConfig {
  CloudinaryConfig._();

  static const String cloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: 'j7mfk67n',
  );

  static const String uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: 'hookin_unsigned',
  );

  static bool get isConfigured =>
      cloudName.trim().isNotEmpty && uploadPreset.trim().isNotEmpty;

  /// Strict 6 MiB upload cap (6,291,456 bytes).
  static const int maxImageBytes = 6 * 1024 * 1024;

  static const Set<String> allowedMimeTypes = {
    'image/jpeg',
    'image/jpg',
    'image/png',
    'image/webp',
  };

  /// Validates image size (<= 6 MiB), optional MIME type, and actual magic bytes.
  /// Throws an [Exception] with a user-facing message before any network call.
  static ValidatedImageUpload validateImageUpload(
    Uint8List bytes, {
    String? mimeType,
  }) {
    if (bytes.length > maxImageBytes) {
      throw Exception('Image must be 6 MB or smaller.');
    }
    final detected = _detectFormat(bytes);
    if (detected == null) {
      throw Exception('Only JPG, PNG and WebP images are supported.');
    }
    if (mimeType != null && mimeType.trim().isNotEmpty) {
      final raw = mimeType.trim().toLowerCase();
      if (!allowedMimeTypes.contains(raw)) {
        throw Exception('Only JPG, PNG and WebP images are supported.');
      }
      final normalized = raw == 'image/jpg' ? 'image/jpeg' : raw;
      if (normalized != detected.mimeType) {
        throw Exception('Only JPG, PNG and WebP images are supported.');
      }
    }
    return detected;
  }

  static ValidatedImageUpload? _detectFormat(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return const ValidatedImageUpload(
        mimeType: 'image/jpeg',
        filename: 'upload.jpg',
      );
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return const ValidatedImageUpload(
        mimeType: 'image/png',
        filename: 'upload.png',
      );
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return const ValidatedImageUpload(
        mimeType: 'image/webp',
        filename: 'upload.webp',
      );
    }
    return null;
  }
}

class ValidatedImageUpload {
  final String mimeType;
  final String filename;
  const ValidatedImageUpload({
    required this.mimeType,
    required this.filename,
  });
}
