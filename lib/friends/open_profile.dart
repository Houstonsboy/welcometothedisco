import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:welcometothedisco/friends/friendprofile.dart';
import 'package:welcometothedisco/userprofile.dart';

/// Opens [uid]'s profile: your own editable profile when it's you, otherwise
/// theirs. [username]/[avatarPath] let the friend profile paint immediately
/// while it loads.
void openUserProfile(
  BuildContext context,
  String uid, {
  String? username,
  String? avatarPath,
}) {
  final id = uid.trim();
  if (id.isEmpty) return;

  if (id == FirebaseAuth.instance.currentUser?.uid) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const UserProfilePage()),
    );
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => FriendProfilePage(
        uid: id,
        initialUsername: username,
        initialAvatarPath: avatarPath,
      ),
    ),
  );
}
