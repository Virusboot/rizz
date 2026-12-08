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
}
