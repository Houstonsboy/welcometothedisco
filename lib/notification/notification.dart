import 'dart:async';
import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:welcometothedisco/models/users_model.dart';
import 'package:welcometothedisco/posts/post_view.dart';
import 'package:welcometothedisco/services/firebase_service.dart';
import 'package:welcometothedisco/services/spotify_service.dart';
import 'package:welcometothedisco/versus/collaboratorbackroom.dart';
import 'package:welcometothedisco/theme/app_theme.dart';
import 'package:welcometothedisco/widgets/net_image.dart';
import 'package:welcometothedisco/utils/user_message.dart';
import 'package:welcometothedisco/friends/open_profile.dart';
import 'package:welcometothedisco/friends/confirm_unfollow.dart';
import 'package:welcometothedisco/services/moderation_service.dart';

const _kPurple = AppTheme.gradientStart;
const _kPink   = AppTheme.gradientEnd;
const _kGreen  = AppTheme.successGreen;

// ── Data model ────────────────────────────────────────────────────────────────

class FollowNotification {
  final String id;
  final String followerID;
  final String followerUsername;
  final String followerAvatar;
  final String followerBio;
  final DateTime? timestamp;
  final bool read;

  /// The recipient already followed the follower, so this follow made it mutual.
  final bool followBack;

  const FollowNotification({
    required this.id,
    required this.followerID,
    required this.followerUsername,
    required this.followerAvatar,
    required this.followerBio,
    this.timestamp,
    required this.read,
    this.followBack = false,
  });

  factory FollowNotification.fromDoc(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    return FollowNotification(
      id: doc.id,
      followerID: d['followerID'] as String? ?? '',
      followerUsername: d['follower_username'] as String? ?? '',
      followerAvatar: d['follower_avatar'] as String? ?? '',
      followerBio: d['follower_bio'] as String? ?? '',
      timestamp: (d['timestamp'] as Timestamp?)?.toDate(),
      read: d['read'] as bool? ?? false,
      followBack: d['follow_back'] as bool? ?? false,
    );
  }
}

class InviteNotification {
  final String id;
  final String authorID;
  final String authorName;
  final String authorAvatar;
  /// Spotify artist IDs (for loading profile images).
  final String artist1ID;
  final String? artist2ID;
  final String artist1Name;
  final String? artist2Name;
  final String versusID;
  final DateTime? timestamp;
  final bool read;

  const InviteNotification({
    required this.id,
    required this.authorID,
    required this.authorName,
    required this.authorAvatar,
    required this.artist1ID,
    this.artist2ID,
    required this.artist1Name,
    this.artist2Name,
    required this.versusID,
    this.timestamp,
    required this.read,
  });

  factory InviteNotification.fromDoc(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final a2 = d['artist2Name'];
    final id2 = d['artist2ID'];
    return InviteNotification(
      id: doc.id,
      authorID: d['authorID'] as String? ?? '',
      authorName: d['authorName'] as String? ?? '',
      authorAvatar: d['author_avatar'] as String? ?? '',
      artist1ID: (d['artist1ID'] as String?)?.trim() ?? '',
      artist2ID: id2 is String && id2.trim().isNotEmpty ? id2.trim() : null,
      artist1Name: d['artist1Name'] as String? ?? '',
      artist2Name: a2 is String && a2.trim().isNotEmpty ? a2.trim() : null,
      versusID: d['versusID'] as String? ?? '',
      timestamp: (d['timestamp'] as Timestamp?)?.toDate(),
      read: d['read'] as bool? ?? false,
    );
  }

  /// e.g. "Lilmaina vs Boutross" or single artist if artist2 omitted.
  String get versusTitle {
    final a1 = artist1Name.trim();
    final a2 = artist2Name?.trim();
    if (a1.isEmpty && (a2 == null || a2.isEmpty)) return 'Versus';
    if (a2 == null || a2.isEmpty) return a1.isEmpty ? 'Versus' : a1;
    if (a1.isEmpty) return a2;
    return '$a1 vs $a2';
  }
}

class MentionNotification {
  final String id;
  final String authorID;
  final String authorName;
  final String authorAvatar;
  final String postID;
  final DateTime? timestamp;
  final bool read;

  const MentionNotification({
    required this.id,
    required this.authorID,
    required this.authorName,
    required this.authorAvatar,
    required this.postID,
    this.timestamp,
    required this.read,
  });

  factory MentionNotification.fromDoc(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    return MentionNotification(
      id: doc.id,
      authorID: d['authorID'] as String? ?? '',
      authorName: d['authorName'] as String? ?? '',
      authorAvatar: d['author_avatar'] as String? ?? '',
      postID: d['postID'] as String? ?? '',
      timestamp: (d['timestamp'] as Timestamp?)?.toDate(),
      read: d['read'] as bool? ?? false,
    );
  }
}

/// One row in the inbox — a follow, a collaboration invite, or a post mention.
class InboxNotificationItem {
  final FollowNotification? follow;
  final InviteNotification? invite;
  final MentionNotification? mention;

  InboxNotificationItem._follow(FollowNotification f)
      : follow = f,
        invite = null,
        mention = null;

  InboxNotificationItem._invite(InviteNotification i)
      : invite = i,
        follow = null,
        mention = null;

  InboxNotificationItem._mention(MentionNotification m)
      : mention = m,
        follow = null,
        invite = null;

  bool get isFollow => follow != null;
  bool get isInvite => invite != null;
  bool get isMention => mention != null;

  String get id => follow?.id ?? invite?.id ?? mention!.id;

  /// Who caused this notification.
  String get senderUid => follow?.followerID ?? invite?.authorID ?? mention!.authorID;
  bool get read => follow?.read ?? invite?.read ?? mention!.read;

  factory InboxNotificationItem.fromDoc(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final t = doc.data()['type'] as String?;
    if (t == 'invite' || t == 'tracks_needed') {
      return InboxNotificationItem._invite(InviteNotification.fromDoc(doc));
    }
    if (t == 'mention') {
      return InboxNotificationItem._mention(MentionNotification.fromDoc(doc));
    }
    return InboxNotificationItem._follow(FollowNotification.fromDoc(doc));
  }
}

// ── Page ──────────────────────────────────────────────────────────────────────

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _notifSub;
  StreamSubscription<UserModel?>? _userSub;

  List<InboxNotificationItem> _allNotifications = [];

  /// Notifications minus any from people the user has blocked (sent before
  /// the block; rules stop new ones).
  List<InboxNotificationItem> get _notifications {
    final blocked = ModerationService.current.value.blocked;
    return _allNotifications.where((n) => !blocked.contains(n.senderUid)).toList();
  }
  Set<String> _followedUids = {};
  bool _loading = true;
  bool _loadFailed = false;
  bool _markedReadAfterRender = false;

  @override
  void initState() {
    super.initState();
    ModerationService.current.addListener(_onModerationChanged);
    _subscribeNotifications();

    _userSub = FirebaseService.getCurrentUserStream().listen((user) {
      if (!mounted) return;
      final ids = user?.friends.map((f) => f.uid).toSet() ?? {};
      if (ids.length != _followedUids.length ||
          !ids.every(_followedUids.contains)) {
        setState(() => _followedUids = ids);
      }
    });

  }

  void _onModerationChanged() => setState(() {});

  void _subscribeNotifications() {
    _notifSub?.cancel();
    _notifSub = FirebaseService.getNotificationsStream().listen((snap) {
      if (!mounted) return;
      setState(() {
        _allNotifications =
            snap.docs.map((d) => InboxNotificationItem.fromDoc(d)).toList();
        _loading = false;
        _loadFailed = false;
      });

      // Once notifications are visible in UI, mark unread items as read.
      if (!_markedReadAfterRender) {
        _markedReadAfterRender = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          FirebaseService.markAllNotificationsRead();
        });
      }
    }, onError: (Object e) {
      // Without this the spinner never stops on a stream error (permission
      // denied, missing index). Offline isn't an error: Firestore serves cache.
      debugPrint('[NotificationsPage] notifications stream failed: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    });
  }

  void _retry() {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    _subscribeNotifications();
  }

  @override
  void dispose() {
    ModerationService.current.removeListener(_onModerationChanged);
    _notifSub?.cancel();
    _userSub?.cancel();
    super.dispose();
  }

  static String? _assetPath(String avatarPath) {
    final p = avatarPath.trim();
    if (p.isEmpty) return null;
    if (p.startsWith('assets/')) return p;
    if (p.startsWith('/')) return p.substring(1);
    return 'assets/images/$p';
  }

  int get _unreadCount => _notifications.where((n) => !n.read).length;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_kPurple, _kPink],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: Colors.white, size: 20),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text(
            'NOTIFICATIONS',
            style: TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w900,
              letterSpacing: 3.5,
            ),
          ),
          actions: [
            if (_unreadCount > 0)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      '$_unreadCount new',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(
          color: Colors.white,
          strokeWidth: 2,
        ),
      );
    }

    if (_loadFailed && _notifications.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Couldn't load your notifications.",
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Check your connection and try again.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            TextButton(onPressed: _retry, child: const Text('Try again')),
          ],
        ),
      );
    }

    if (_notifications.isEmpty) {
      return Center(
            child: Column(
          mainAxisSize: MainAxisSize.min,
              children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.1),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.2),
                  width: 1,
                ),
              ),
              child: Icon(
                Icons.notifications_off_outlined,
                color: Colors.white.withValues(alpha: 0.5),
                size: 38,
              ),
            ),
            const SizedBox(height: 20),
                Text(
              'No notifications yet',
                  style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Follows, collaboration invites, and post tags will show up here',
                  style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
                    fontSize: 12,
              ),
            ),
        ],
      ),
    );
  }

    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 0, sigmaY: 0),
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          physics: const BouncingScrollPhysics(),
          itemCount: _notifications.length,
          separatorBuilder: (_, __) => Divider(
            height: 0,
            indent: 72,
            color: Colors.white.withValues(alpha: 0.08),
          ),
          itemBuilder: (context, i) {
            final item = _notifications[i];
            if (item.isFollow) {
              final n = item.follow!;
              return _FollowNotificationRow(
                key: ValueKey(item.id),
                notification: n,
                assetPath: _assetPath(n.followerAvatar),
                isFollowing: _followedUids.contains(n.followerID),
                onFollowBack: () => FirebaseService.addFriend(
                  friendUid: n.followerID,
                  friendUsername: n.followerUsername,
                  friendAvatarPath: n.followerAvatar,
                ),
              );
            }
            if (item.isInvite) {
              final inv = item.invite!;
              return _InviteNotificationRow(
                key: ValueKey(item.id),
                notification: inv,
                assetPath: _assetPath(inv.authorAvatar),
              );
            }
            final mention = item.mention!;
            return _MentionNotificationRow(
              key: ValueKey(item.id),
              notification: mention,
              assetPath: _assetPath(mention.authorAvatar),
            );
          },
        ),
      ),
    );
  }
}

// ── Notification row ──────────────────────────────────────────────────────────

class _FollowNotificationRow extends StatefulWidget {
  final FollowNotification notification;
  final String? assetPath;
  final bool isFollowing;
  final Future<void> Function() onFollowBack;

  const _FollowNotificationRow({
    super.key,
    required this.notification,
    required this.isFollowing,
    required this.onFollowBack,
    this.assetPath,
  });

  @override
  State<_FollowNotificationRow> createState() => _FollowNotificationRowState();
}

class _FollowNotificationRowState extends State<_FollowNotificationRow> {
  // Set by this row's own follow/unfollow, so the button flips immediately
  // instead of waiting for the page's live friends list to catch up.
  bool? _localFollowing;
  bool _loading = false;

  bool get _isFollowing => _localFollowing ?? widget.isFollowing;

  /// Follow back, or (from "Following") unfollow after confirming.
  Future<void> _handleFollowBack() async {
    if (_loading) return;
    final unfollow = _isFollowing;
    if (unfollow &&
        !await confirmUnfollow(context, widget.notification.followerUsername)) {
      return;
    }
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      if (unfollow) {
        await FirebaseService.removeFriend(widget.notification.followerID);
      } else {
        await widget.onFollowBack();
      }
      if (mounted) setState(() => _localFollowing = !unfollow);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              userMessage(e,
                  fallback: unfollow
                      ? "Couldn't unfollow. Please try again."
                      : "Couldn't follow back. Please try again."),
              style: const TextStyle(fontSize: 13)),
          backgroundColor: _kPink.withValues(alpha: 0.85),
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.notification;
    final isUnread = !n.read;

    // Tapping the row opens the follower's profile; the Follow back button
    // inside handles its own taps.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => openUserProfile(
        context,
        n.followerID,
        username: n.followerUsername,
        avatarPath: n.followerAvatar,
      ),
      child: AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: isUnread ? _kGreen.withValues(alpha: 0.13) : Colors.transparent,
        border: isUnread
            ? Border.all(color: _kGreen.withValues(alpha: 0.28), width: 1)
            : null,
      ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
          _NotifAvatar(assetPath: widget.assetPath, isUnread: isUnread),
          const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                        n.followerUsername.isNotEmpty
                            ? n.followerUsername
                            : 'Unknown',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.1,
                              ),
                            ),
                          ),
                          if (isUnread) ...[
                            const SizedBox(width: 6),
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                          color: _kGreen,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                if (n.followerBio.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                    n.followerBio,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.42),
                          fontSize: 12,
                    ),
                        ),
                      ],
                      const SizedBox(height: 2),
                      Text(
                  '${n.followBack ? 'followed you back' : 'started following you'}'
                  ' · ${_formatTime(n.timestamp)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.32),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: _handleFollowBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: _isFollowing
                ? const LinearGradient(
                        colors: [_kPurple, _kPink],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
                color: _isFollowing || _loading
                    ? null
                    : Colors.white.withValues(alpha: 0.15),
                border: Border.all(
                  color: _isFollowing
                      ? Colors.transparent
                      : Colors.white.withValues(alpha: 0.3),
                  width: 0.8,
                ),
                boxShadow: _isFollowing
                    ? [
                        BoxShadow(
                          color: _kPink.withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        )
                      ]
                    : [],
              ),
              child: _loading
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                    )
                  : Text(
                      _isFollowing ? 'Following' : 'Follow Back',
                      style: TextStyle(
                        color: Colors.white
                            .withValues(alpha: _isFollowing ? 1.0 : 0.9),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
              ),
            ),
          ),
      ],
      ),
    ),
    );
  }
}

// ── Invite row: Spotify artist avatars + names ─────────────────────────────

class _InviteArtistMatchupStrip extends StatefulWidget {
  final InviteNotification notification;

  const _InviteArtistMatchupStrip({required this.notification});

  @override
  State<_InviteArtistMatchupStrip> createState() =>
      _InviteArtistMatchupStripState();
}

class _InviteArtistMatchupStripState extends State<_InviteArtistMatchupStrip> {
  static const double _avatarSize = 28;

  String? _img1Url;
  String? _img2Url;

  InviteNotification get _n => widget.notification;

  @override
  void initState() {
    super.initState();
    _loadImages();
  }

  Future<void> _loadImages() async {
    final id1 = _n.artist1ID.trim();
    final id2 = _n.artist2ID?.trim() ?? '';
    if (id1.isEmpty && id2.isEmpty) return;
    final api = SpotifyService.api;
    try {
      final d1 = id1.isNotEmpty ? await api.getArtistDetails(id1) : null;
      final d2 = id2.isNotEmpty ? await api.getArtistDetails(id2) : null;
      if (!mounted) return;
      setState(() {
        _img1Url = d1?.imageUrl;
        _img2Url = d2?.imageUrl;
      });
    } catch (_) {}
  }

  Widget _miniArtistAvatar(String? imageUrl, String name) {
    final t = name.trim();
    final initial = t.isEmpty ? '?' : t.substring(0, 1).toUpperCase();
    return Container(
      width: _avatarSize,
      height: _avatarSize,
          decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.22), width: 1),
        color: Colors.white.withValues(alpha: 0.08),
      ),
      child: ClipOval(
        child: imageUrl != null && imageUrl.isNotEmpty
            ? NetImage(
                imageUrl,
                fit: BoxFit.cover,
                width: _avatarSize,
                height: _avatarSize,
                errorBuilder: (_, __, ___) => _avatarFallback(initial),
              )
            : _avatarFallback(initial),
      ),
    );
  }

  Widget _avatarFallback(String initial) => Center(
          child: Text(
          initial,
            style: TextStyle(
            color: Colors.white.withValues(alpha: 0.75),
            fontSize: 11,
              fontWeight: FontWeight.w700,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hasSecond =
        _n.artist2Name != null && _n.artist2Name!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _miniArtistAvatar(_img1Url, _n.artist1Name),
            if (hasSecond) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  'VS',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.45),
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              _miniArtistAvatar(_img2Url, _n.artist2Name ?? ''),
            ],
          ],
        ),
        const SizedBox(height: 5),
        Text(
          _n.versusTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.15,
            height: 1.2,
          ),
        ),
      ],
    );
  }
}

// ── Collaboration invite row ────────────────────────────────────────────────

class _InviteNotificationRow extends StatelessWidget {
  final InviteNotification notification;
  final String? assetPath;

  const _InviteNotificationRow({
    super.key,
    required this.notification,
    this.assetPath,
  });

  static String _displayName(String raw) {
    var s = raw.trim();
    if (s.startsWith('@')) s = s.substring(1);
    return s.isEmpty ? 'Someone' : s;
  }

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final isUnread = !n.read;
    final authorLabel = _displayName(n.authorName);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          final id = n.versusID.trim();
          if (id.isEmpty) return;
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CollaboratorBackroom(versusID: id),
            ),
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
            color: isUnread ? _kPink.withValues(alpha: 0.12) : Colors.transparent,
            border: isUnread
                ? Border.all(color: _kPink.withValues(alpha: 0.35), width: 1)
                : null,
      ),
      child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              GestureDetector(
                onTap: () => openUserProfile(
                  context,
                  n.authorID,
                  username: n.authorName,
                  avatarPath: n.authorAvatar,
                ),
                child: _NotifAvatar(assetPath: assetPath, isUnread: isUnread)),
              const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
              children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Expanded(
                          child: _InviteArtistMatchupStrip(notification: n),
                        ),
                        if (isUnread) ...[
                          const SizedBox(width: 6),
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: _kPink,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'by $authorLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.55),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                      'Inviting you to collaborate · ${_formatTime(n.timestamp)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.32),
                    fontSize: 11,
                        height: 1.25,
                  ),
                ),
              ],
            ),
          ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Mention row: "author mentioned you in a post" ──────────────────────────────

class _MentionNotificationRow extends StatefulWidget {
  final MentionNotification notification;
  final String? assetPath;

  const _MentionNotificationRow({
    super.key,
    required this.notification,
    this.assetPath,
  });

  @override
  State<_MentionNotificationRow> createState() =>
      _MentionNotificationRowState();
}

class _MentionNotificationRowState extends State<_MentionNotificationRow> {
  bool _opening = false;

  static String _displayName(String raw) {
    var s = raw.trim();
    if (s.startsWith('@')) s = s.substring(1);
    return s.isEmpty ? 'Someone' : s;
  }

  Future<void> _openPost() async {
    final postId = widget.notification.postID.trim();
    if (postId.isEmpty || _opening) return;
    setState(() => _opening = true);
    try {
      final post = await FirebaseService.getPostStream(postId).first;
      if (!mounted) return;
      if (post == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This post is no longer available',
                style: TextStyle(fontSize: 13)),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => PostDetailScreen(post: post)),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.notification;
    final isUnread = !n.read;
    final authorLabel = _displayName(n.authorName);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _openPost,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: isUnread ? _kPurple.withValues(alpha: 0.13) : Colors.transparent,
            border: isUnread
                ? Border.all(color: _kPurple.withValues(alpha: 0.32), width: 1)
                : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: () => openUserProfile(
                  context,
                  n.authorID,
                  username: n.authorName,
                  avatarPath: n.authorAvatar,
                ),
                child: _NotifAvatar(assetPath: widget.assetPath, isUnread: isUnread)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            authorLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                        if (isUnread) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: _kPurple,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'mentioned you in a post · ${_formatTime(n.timestamp)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.32),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (_opening) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Avatar ────────────────────────────────────────────────────────────────────

class _NotifAvatar extends StatelessWidget {
  final String? assetPath;
  final bool isUnread;

  const _NotifAvatar({this.assetPath, required this.isUnread});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: isUnread
            ? const LinearGradient(
                colors: [Color(0xFF16A34A), _kGreen],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: isUnread ? null : Colors.white.withValues(alpha: 0.15),
        border: isUnread
            ? null
            : Border.all(color: Colors.white.withValues(alpha: 0.2), width: 1.5),
      ),
      child: Padding(
        padding: EdgeInsets.all(isUnread ? 2.5 : 0),
        child: CircleAvatar(
          backgroundColor: Colors.white.withValues(alpha: 0.1),
          backgroundImage:
              assetPath != null ? AssetImage(assetPath!) : null,
          child: assetPath == null
              ? Icon(Icons.person_rounded,
                  color: Colors.white.withValues(alpha: 0.6), size: 28)
              : null,
        ),
      ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

String _formatTime(DateTime? time) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${(diff.inDays / 7).floor()}w ago';
}
