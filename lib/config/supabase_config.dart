class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://eiqgtiumjqrribhlznkk.supabase.co',
  );

  /// Publishable key aman dipakai di client bersama RLS.
  /// Bisa di-override via --dart-define=SUPABASE_PUBLISHABLE_KEY=...
  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_P2wUwjM4K2olGFhXSbTswA_2EWMVY6y',
  );
}
