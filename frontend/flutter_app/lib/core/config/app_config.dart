/// Environment configuration for RaahAI Frontend v2.
/// Reads configuration passed via `--dart-define` with safe defaults.
class AppConfig {
  const AppConfig._();

  /// Base URL of the backend API (e.g., http://localhost:8000).
  /// For Android emulator, use `--dart-define=API_BASE_URL=http://10.0.2.2:8000`.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8000',
  );

  /// API route prefix.
  static const String apiPrefix = '/api/v1';

  /// Full API base URL including prefix.
  static String get fullApiUrl => '$apiBaseUrl$apiPrefix';

  /// Whether FCM push notifications are enabled.
  static const bool enableFcm = bool.fromEnvironment(
    'ENABLE_FCM',
    defaultValue: false,
  );

  /// Optional multipart proof-upload endpoint path or URL (Option A).
  static const String proofUploadEndpoint = String.fromEnvironment(
    'PROOF_UPLOAD_ENDPOINT',
    defaultValue: '',
  );

  static bool get hasProofUploadEndpoint =>
      proofUploadEndpoint.trim().isNotEmpty;

  /// Application runtime environment: development, staging, production.
  static const String appEnv = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'development',
  );

  /// Application version displayed on Profile/About screens.
  static const String appVersion = '1.0.0+1';

  /// Whether the app is running in development mode.
  static bool get isDevelopment => appEnv == 'development';

  /// Whether the app is running in production mode.
  static bool get isProduction => appEnv == 'production';
}
