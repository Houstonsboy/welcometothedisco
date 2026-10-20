import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:welcometothedisco/models/users_model.dart';

/// Caches the authenticated user's profile locally so screens can reuse it
/// without repeatedly hitting Firestore for initial paint.
class UserProfileCacheService {
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  static const _cachedUserKey = 'cached_firebase_user_profile_v1';

  /// In-memory copy of the stored profile. Keychain/Keystore reads cost
  /// milliseconds plus a JSON decode, and most screens read the profile.
  static UserModel? _memory;

  /// The profile last written to storage, serialized (without `cached_at`).
  /// The live profile stream has several subscribers that each deliver the
  /// same snapshot, so most saves are of an unchanged profile and are skipped.
  static String? _lastWritten;

  static Map<String, dynamic> _payload(UserModel user) => <String, dynamic>{
        'id': user.id,
        'username': user.username,
        'bio': user.bio,
        'avatar_path': user.avatarPath,
        'friends': user.friends.map((f) => f.toMap()).toList(),
        'favorite_albums': user.favoriteAlbums.map((a) => a.toMap()).toList(),
      };

  /// Caches [user]; writes to secure storage only when the profile changed.
  static Future<void> saveUser(UserModel user) async {
    _memory = user;
    final payload = _payload(user);
    final serialized = jsonEncode(payload);
    if (serialized == _lastWritten) return;
    _lastWritten = serialized;
    await _storage.write(
      key: _cachedUserKey,
      value: jsonEncode({...payload, 'cached_at': DateTime.now().toIso8601String()}),
    );
    debugPrint('[UserProfileCacheService] cached uid=${user.id}');
  }

  static Future<UserModel?> readUser({String? expectedUid}) async {
    final memory = _memory;
    if (memory != null &&
        (expectedUid == null || expectedUid.trim().isEmpty || memory.id == expectedUid.trim())) {
      return memory;
    }
    final raw = await _storage.read(key: _cachedUserKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;

      final id = (decoded['id'] as String?)?.trim() ?? '';
      if (id.isEmpty) return null;
      if (expectedUid != null && expectedUid.trim().isNotEmpty && id != expectedUid.trim()) {
        return null;
      }

      final rawFriends = decoded['friends'] as List<dynamic>? ?? const [];
      final friends = rawFriends
          .whereType<Map<String, dynamic>>()
          .map(FriendEntry.fromMap)
          .toList();

      final rawFavoriteAlbums =
          decoded['favorite_albums'] as List<dynamic>? ?? const [];
      final favoriteAlbums = rawFavoriteAlbums
          .whereType<Map<String, dynamic>>()
          .map(FavoriteAlbumEntry.fromMap)
          .toList();

      final user = UserModel(
        id: id,
        username: (decoded['username'] as String?) ?? '',
        bio: (decoded['bio'] as String?) ?? '',
        avatarPath: (decoded['avatar_path'] as String?) ?? '',
        friends: friends,
        favoriteAlbums: favoriteAlbums,
      );
      _memory = user;
      _lastWritten = jsonEncode(_payload(user));
      return user;
    } catch (e) {
      debugPrint('[UserProfileCacheService] readUser parse error: $e');
      return null;
    }
  }

  static Future<void> clear() async {
    _memory = null;
    _lastWritten = null;
    await _storage.delete(key: _cachedUserKey);
    debugPrint('[UserProfileCacheService] cache cleared');
  }
}
