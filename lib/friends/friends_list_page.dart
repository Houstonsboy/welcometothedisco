import 'package:flutter/material.dart';
import 'package:welcometothedisco/friends/follow_button.dart';
import 'package:welcometothedisco/friends/open_profile.dart';
import 'package:welcometothedisco/models/users_model.dart';
import 'package:welcometothedisco/theme/app_theme.dart';

/// The people a user follows (their `friends` list), opened from the friend
/// count on a profile. Rows show the name/avatar saved at follow time; tapping
/// one opens that person's current profile.
class FriendsListPage extends StatelessWidget {
  const FriendsListPage({super.key, required this.title, required this.friends});

  final String title;
  final List<FriendEntry> friends;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.gradientStart, AppTheme.gradientEnd],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Colors.white,
          title: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        body: friends.isEmpty
            ? Center(
                child: Text(
                  'Not following anyone yet.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 14,
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                itemCount: friends.length,
                separatorBuilder: (_, __) =>
                    Divider(height: 1, color: Colors.white.withValues(alpha: 0.12)),
                itemBuilder: (context, i) => _FriendRow(friend: friends[i]),
              ),
      ),
    );
  }
}

class _FriendRow extends StatelessWidget {
  const _FriendRow({required this.friend});

  final FriendEntry friend;

  static String? _assetPath(String avatarPath) {
    final p = avatarPath.trim();
    if (p.isEmpty) return null;
    if (p.startsWith('assets/')) return p;
    if (p.startsWith('/')) return p.substring(1);
    return 'assets/images/$p';
  }

  @override
  Widget build(BuildContext context) {
    final name = friend.username.isNotEmpty ? friend.username : 'User';
    final asset = _assetPath(friend.avatarPath);
    final fallback = Container(
      color: Colors.white.withValues(alpha: 0.2),
      child: Icon(Icons.person_rounded, color: Colors.white.withValues(alpha: 0.8)),
    );

    return InkWell(
      onTap: () => openUserProfile(
        context,
        friend.uid,
        username: friend.username,
        avatarPath: friend.avatarPath,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            ClipOval(
              child: SizedBox(
                width: 44,
                height: 44,
                child: asset == null
                    ? fallback
                    : Image.asset(asset, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            FollowButton(
              uid: friend.uid,
              username: friend.username,
              avatarPath: friend.avatarPath,
            ),
          ],
        ),
      ),
    );
  }
}
