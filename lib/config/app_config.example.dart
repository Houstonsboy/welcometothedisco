// lib/config/app_config.example.dart
// Template for lib/config/app_config.dart, which is gitignored. Copy it:
//   cp lib/config/app_config.example.dart lib/config/app_config.dart
// and fill in the real Spotify client ID from the Spotify developer dashboard.
// CI copies this file as-is, so the app compiles and tests run without it.
class AppConfig {
  static const spotifyClientId = 'YOUR_SPOTIFY_CLIENT_ID';
  static const spotifyRedirectUri = 'welcometothedisco://callback';
  static const spotifyScopes =
      'user-read-private user-read-email user-read-playback-state '
      'user-modify-playback-state user-top-read';
}
