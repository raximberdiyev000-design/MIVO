/// Central app configuration.
///
/// Change [appName] to rename the app inside the UI. (The launcher name is
/// set separately in AndroidManifest.xml - see README.)
///
/// Supabase credentials are injected at build time with
/// `--dart-define-from-file=.env`. Only the public anon key is ever used.
class AppConfig {
  AppConfig._();

  static const String appName = 'MIVO';
  static const String tagline = 'Fast, private, beautiful messaging';

  static const String supabaseUrl =
      String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseUrl.contains('YOUR-PROJECT-REF');

  /// Replace this file to change the logo everywhere in the app.
  static const String logoAsset = 'assets/images/logo.png';
}
