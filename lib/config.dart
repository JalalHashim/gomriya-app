class AppConfig {
  static const supabaseUrl = 'https://pjvuwztmdvnbfzshymfl.supabase.co';
  static const supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBqdnV3enRtZHZuYmZ6c2h5bWZsIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTg2OTUwNDMsImV4cCI6MjExNDI3MTA0M30.8K123eZ5u89iah68YBVz0_7StRWK18vGAb_KlYyKNDE';
  /// Google Maps API key (Maps SDK for Android + iOS, billing enabled).
  /// Empty = fall back to Apple MapKit (iOS) / flutter_map (Android) so
  /// the map still works. When a key is supplied it must ALSO be put in
  /// AndroidManifest meta-data com.google.android.geo.API_KEY and in
  /// AppDelegate GMSServices.provideAPIKey (same key, or platform keys).
  static const googleMapsApiKey = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: '',
  );
}
