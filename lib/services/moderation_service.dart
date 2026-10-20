import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:welcometothedisco/services/firebase_service.dart';

/// What the signed-in user has chosen not to see.
@immutable
class Moderation {
  const Moderation({
    this.blocked = const {},
    this.hiddenPosts = const {},
    this.hiddenVersus = const {},
  });

  final Set<String> blocked;
  final Set<String> hiddenPosts;
  final Set<String> hiddenVersus;

  bool hidesPost(String postId, String authorId) =>
      hiddenPosts.contains(postId) || blocked.contains(authorId);

  bool hidesVersus(String versusId, Iterable<String> participantUids) =>
      hiddenVersus.contains(versusId) || participantUids.any(blocked.contains);

  static Set<String> _ids(Object? raw) =>
      raw is List ? raw.whereType<String>().toSet() : const {};

  factory Moderation.fromMap(Map<String, dynamic>? d) => Moderation(
        blocked: _ids(d?['blocked']),
        hiddenPosts: _ids(d?['hidden_posts']),
        hiddenVersus: _ids(d?['hidden_versus']),
      );
}

/// Reasons a report can give; must match `reports` in firestore.rules.
enum ReportReason {
  spam('spam', 'Spam'),
  harassment('harassment', 'Harassment or bullying'),
  hate('hate', 'Hate speech'),
  sexual('sexual', 'Sexual content'),
  violence('violence', 'Violence or threats'),
  impersonation('impersonation', 'Pretending to be someone else'),
  other('other', 'Something else');

  const ReportReason(this.code, this.label);
  final String code;
  final String label;
}

enum ReportTarget { post, versus, user }

/// Reports, blocks and hidden content for the signed-in user. The choices live
/// in users/{uid}/private/moderation (owner-only); rules and Cloud Functions
/// also read `blocked` to stop blocked users notifying or pushing to you.
class ModerationService {
  ModerationService._();

  static final _db = FirebaseFirestore.instance;

  /// Live moderation state for the signed-in user; empty when signed out.
  static final ValueNotifier<Moderation> current = ValueNotifier(const Moderation());

  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  static String? _uid;

  static DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('users').doc(uid).collection('private').doc('moderation');

  /// Follows the signed-in user's moderation doc. Call on every auth change.
  static void start(String? uid) {
    if (uid == _uid) return;
    _sub?.cancel();
    _sub = null;
    _uid = uid;
    current.value = const Moderation();
    if (uid == null) return;
    _sub = _doc(uid).snapshots().listen(
          (snap) => current.value = Moderation.fromMap(snap.data()),
          onError: (Object e) => debugPrint('[ModerationService] stream failed: $e'),
        );
  }

  static String _requireUid() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('User not logged in');
    return uid;
  }

  /// Files a report (emailed to support by onReportCreated) and hides a
  /// reported post or versus from the reporter straight away.
  static Future<void> report({
    required ReportTarget target,
    required String targetId,
    String targetOwnerId = '',
    required ReportReason reason,
    String details = '',
  }) async {
    final uid = _requireUid();
    final trimmed = details.trim();
    await _db.collection('reports').add({
      'reporterID': uid,
      'targetType': target.name,
      'targetID': targetId,
      'targetOwnerID': targetOwnerId,
      'reason': reason.code,
      'details': trimmed.length > 1000 ? trimmed.substring(0, 1000) : trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });
    final field = switch (target) {
      ReportTarget.post => 'hidden_posts',
      ReportTarget.versus => 'hidden_versus',
      ReportTarget.user => null,
    };
    if (field != null) {
      await _doc(uid).set({field: FieldValue.arrayUnion([targetId])}, SetOptions(merge: true));
    }
  }

  /// Blocks [otherUid]: hides their posts and versus, stops their
  /// notifications and pushes to you, and unfollows them.
  static Future<void> block(String otherUid) async {
    final uid = _requireUid();
    if (otherUid == uid) throw Exception("You can't block yourself");
    await _doc(uid).set({
      'blocked': FieldValue.arrayUnion([otherUid]),
    }, SetOptions(merge: true));
    await FirebaseService.removeFriend(otherUid);
  }

  static Future<void> unblock(String otherUid) async {
    final uid = _requireUid();
    await _doc(uid).set({
      'blocked': FieldValue.arrayRemove([otherUid]),
    }, SetOptions(merge: true));
  }
}
