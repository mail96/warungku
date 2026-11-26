class SupabaseConfig {
  // Bisa diisi via --dart-define atau langsung tempel URL & Anon Key dari Supabase Project Settings > API
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://llbyxbirjkljoambbawa.supabase.co',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_iDlRQQi05cUgE-9Y98bh5A_DSggtYfd"',
  );

  static bool get isConfigured =>
      !url.contains('llbyxbirjkljoambbawa') &&
      anonKey != 'sb_publishable_iDlRQQi05cUgE-9Y98bh5A_DSggtYfd"';
}
