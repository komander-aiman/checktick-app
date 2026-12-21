/// App configuration. Either edit the defaults here, or pass values at build time:
///
///   flutter run --dart-define=API_BASE_URL=https://checktick-api.onrender.com \
///               --dart-define=CLOUDINARY_CLOUD_NAME=yourcloud \
///               --dart-define=CLOUDINARY_UPLOAD_PRESET=checktick_unsigned
class AppConfig {
  /// Our Flask API on Render (no trailing slash).
  /// For a local API on the Android emulator use http://10.0.2.2:5000
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://checktick-api.onrender.com',
  );

  /// Cloudinary: Settings > Upload > Upload presets > add an *unsigned* preset.
  static const cloudinaryCloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: 'YOUR_CLOUD_NAME',
  );
  static const cloudinaryUploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: 'checktick_unsigned',
  );

  static const defaultSessionMinutes = 10;
  static const lowAttendancePercent = 80.0;
}
