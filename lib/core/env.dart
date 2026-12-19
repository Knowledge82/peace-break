// Build-time configuration (ADR-007).
//
// Values come from `--dart-define-from-file=env.json` (env.json is in
// .gitignore; env.example.json is the template). Nothing secret is ever
// written in the source code.
//
// String.fromEnvironment is evaluated at COMPILE time: changing env.json
// requires a new `flutter run`, hot reload is not enough.

abstract final class Env {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  /// "fake" (in-memory backend, default) or "supabase".
  static const String backend =
      String.fromEnvironment('BACKEND', defaultValue: 'fake');

  /// Password of the in-memory seeded players (fake backend only).
  static const String fakePassword = String.fromEnvironment('FAKE_PASSWORD');

  static bool get useSupabase => backend == 'supabase';

  /// Human-readable list of what is missing, empty when config is complete.
  static List<String> get problems => [
        if (useSupabase && supabaseUrl.isEmpty) 'SUPABASE_URL is empty',
        if (useSupabase && supabaseAnonKey.isEmpty)
          'SUPABASE_ANON_KEY is empty',
        if (!useSupabase && fakePassword.isEmpty) 'FAKE_PASSWORD is empty',
      ];
}
