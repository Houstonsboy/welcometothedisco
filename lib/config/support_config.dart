// lib/config/support_config.dart
// Public contact details shown in the app (not secrets, so committed).
// Keep in sync with docs/privacy-policy.md and the store listings.
class SupportConfig {
  /// Where users write to, and where content reports are emailed
  /// (functions/.env SUPPORT_EMAIL).
  static const supportEmail = 'giftgichuhi4138+jukebox@gmail.com';

  /// Hosted privacy policy. Null until docs/privacy-policy.md is published;
  /// the in-app link is hidden while it's null.
  static const String? privacyPolicyUrl = null;
}
