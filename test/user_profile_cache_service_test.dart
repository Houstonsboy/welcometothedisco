// test/user_profile_cache_service_test.dart
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:welcometothedisco/models/users_model.dart';
import 'package:welcometothedisco/services/user_profile_cache_service.dart';

const _key = 'cached_firebase_user_profile_v1';
const _storage = FlutterSecureStorage();

UserModel _user({String id = 'alice', String username = 'alice', String bio = ''}) => UserModel(
      id: id,
      username: username,
      bio: bio,
      avatarPath: 'avatar1.jpeg',
      friends: [FriendEntry(uid: 'bob', username: 'bob', avatarPath: '')],
      favoriteAlbums: const [],
    );

Future<String?> _cachedAt() async {
  final raw = await _storage.read(key: _key);
  return raw == null ? null : (jsonDecode(raw) as Map<String, dynamic>)['cached_at'] as String?;
}

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await UserProfileCacheService.clear();
  });

  test('an unchanged profile is not rewritten to secure storage', () async {
    await UserProfileCacheService.saveUser(_user());
    final first = await _cachedAt();
    await Future<void>.delayed(const Duration(milliseconds: 5));

    for (var i = 0; i < 5; i++) {
      await UserProfileCacheService.saveUser(_user()); // e.g. 5 stream subscribers
    }
    expect(await _cachedAt(), first);
  });

  test('a changed profile is written', () async {
    await UserProfileCacheService.saveUser(_user());
    await UserProfileCacheService.saveUser(_user(bio: 'new bio'));

    final stored = jsonDecode((await _storage.read(key: _key))!) as Map<String, dynamic>;
    expect(stored['bio'], 'new bio');
  });

  test('reads come from memory after a save, and are scoped to the uid', () async {
    await UserProfileCacheService.saveUser(_user());
    await _storage.delete(key: _key); // memory alone must answer

    expect((await UserProfileCacheService.readUser(expectedUid: 'alice'))?.username, 'alice');
    expect(await UserProfileCacheService.readUser(expectedUid: 'bob'), isNull);
  });

  test('a profile already in storage is loaded once and then not rewritten', () async {
    FlutterSecureStorage.setMockInitialValues({
      _key: jsonEncode({
        'id': 'alice', 'username': 'alice', 'bio': '', 'avatar_path': 'avatar1.jpeg',
        'friends': [{'uid': 'bob', 'username': 'bob', 'avatar_path': ''}],
        'favorite_albums': [], 'cached_at': 'from-last-session',
      }),
    });
    expect((await UserProfileCacheService.readUser(expectedUid: 'alice'))?.username, 'alice');

    await UserProfileCacheService.saveUser(_user());
    expect(await _cachedAt(), 'from-last-session');
  });

  test('clear forgets the profile in memory and storage', () async {
    await UserProfileCacheService.saveUser(_user());
    await UserProfileCacheService.clear();

    expect(await UserProfileCacheService.readUser(expectedUid: 'alice'), isNull);
    expect(await _storage.read(key: _key), isNull);
  });
}
