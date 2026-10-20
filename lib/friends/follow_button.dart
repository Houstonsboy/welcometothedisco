import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:welcometothedisco/friends/confirm_unfollow.dart';
import 'package:welcometothedisco/models/users_model.dart';
import 'package:welcometothedisco/services/firebase_service.dart';
import 'package:welcometothedisco/theme/app_theme.dart';
import 'package:welcometothedisco/utils/user_message.dart';
import 'package:welcometothedisco/widgets/once_builders.dart';
import 'package:welcometothedisco/widgets/tap_target.dart';

/// Follow / Following pill for another user's profile. "Following" unfollows
/// after a confirmation. The state comes from the signed-in user's live
/// friends list, so it stays right after following from Find Friends or
/// Notifications. Renders nothing on your own profile.
class FollowButton extends StatefulWidget {
  const FollowButton({
    super.key,
    required this.uid,
    required this.username,
    required this.avatarPath,
  });

  final String uid;
  final String username;
  final String avatarPath;

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  // Set by this button's own follow/unfollow so it flips before the live
  // friends list catches up, and dropped once the list agrees, so later
  // changes made elsewhere still show.
  bool? _localFollowing;
  bool _loading = false;

  Future<void> _toggle(bool following) async {
    if (_loading) return;
    if (following && !await confirmUnfollow(context, widget.username)) return;
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      if (following) {
        await FirebaseService.removeFriend(widget.uid);
      } else {
        await FirebaseService.addFriend(
          friendUid: widget.uid,
          friendUsername: widget.username,
          friendAvatarPath: widget.avatarPath,
        );
      }
      if (mounted) setState(() => _localFollowing = !following);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(userMessage(e,
            fallback: following
                ? "Couldn't unfollow. Please try again."
                : "Couldn't follow. Please try again.")),
        backgroundColor: AppTheme.gradientEnd.withValues(alpha: 0.85),
        behavior: SnackBarBehavior.floating,
      ));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.uid == FirebaseAuth.instance.currentUser?.uid) {
      return const SizedBox.shrink();
    }
    return OnceStreamBuilder<UserModel?>(
      create: FirebaseService.getCurrentUserStream,
      builder: (context, snapshot) {
        final me = snapshot.data;
        if (me == null) return const SizedBox.shrink();
        final live = me.friends.any((f) => f.uid == widget.uid);
        if (_localFollowing == live) _localFollowing = null;
        final following = _localFollowing ?? live;
        final name = widget.username.isEmpty ? 'this user' : widget.username;

        return TapTarget(
          label: following ? 'Following $name. Tap to unfollow' : 'Follow $name',
          onTap: _loading ? null : () => _toggle(following),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: following
                  ? null
                  : const LinearGradient(
                      colors: [AppTheme.gradientStart, AppTheme.gradientEnd],
                    ),
              color: following ? Colors.white.withValues(alpha: 0.1) : null,
              border: Border.all(
                color: Colors.white.withValues(alpha: following ? 0.35 : 0.0),
                width: 0.8,
              ),
            ),
            child: _loading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Text(
                    following ? 'Following' : 'Follow',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        );
      },
    );
  }
}
