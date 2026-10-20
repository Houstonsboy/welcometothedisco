import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:welcometothedisco/services/moderation_service.dart';
import 'package:welcometothedisco/utils/user_message.dart';
import 'package:welcometothedisco/widgets/report_sheet.dart';

enum _Action { report, block, unblock }

/// "More options" (⋮) on someone else's post, versus or profile: report the
/// content, or block / unblock the person behind it. Renders nothing on your
/// own content.
class ModerationMenu extends StatelessWidget {
  const ModerationMenu({
    super.key,
    required this.target,
    required this.targetId,
    required this.ownerUid,
    required this.ownerName,
    this.color,
  });

  final ReportTarget target;
  final String targetId;
  final String ownerUid;
  final String ownerName;
  final Color? color;

  String get _what => switch (target) {
        ReportTarget.post => 'post',
        ReportTarget.versus => 'versus',
        ReportTarget.user => 'user',
      };

  @override
  Widget build(BuildContext context) {
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (ownerUid.isEmpty || ownerUid == me) return const SizedBox.shrink();
    final name = ownerName.trim().isEmpty ? 'this user' : ownerName.trim();

    return ValueListenableBuilder<Moderation>(
      valueListenable: ModerationService.current,
      builder: (context, moderation, _) {
        final blocked = moderation.blocked.contains(ownerUid);
        return PopupMenuButton<_Action>(
          tooltip: 'More options',
          icon: Icon(Icons.more_vert_rounded, color: color ?? Colors.white.withValues(alpha: 0.8)),
          onSelected: (action) => _onSelected(context, action, name),
          itemBuilder: (_) => [
            PopupMenuItem(value: _Action.report, child: Text('Report $_what')),
            if (blocked)
              PopupMenuItem(value: _Action.unblock, child: Text('Unblock $name'))
            else
              PopupMenuItem(value: _Action.block, child: Text('Block $name')),
          ],
        );
      },
    );
  }

  Future<void> _onSelected(BuildContext context, _Action action, String name) async {
    switch (action) {
      case _Action.report:
        await showReportSheet(context, target: target, targetId: targetId, targetOwnerId: ownerUid);
      case _Action.block:
        if (!await _confirmBlock(context, name) || !context.mounted) return;
        await _run(context, () => ModerationService.block(ownerUid), 'Blocked $name.',
            "Couldn't block $name. Please try again.");
      case _Action.unblock:
        await _run(context, () => ModerationService.unblock(ownerUid), 'Unblocked $name.',
            "Couldn't unblock $name. Please try again.");
    }
  }

  static Future<bool> _confirmBlock(BuildContext context, String name) async {
    final ok = await showAdaptiveDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog.adaptive(
        title: Text('Block $name?'),
        content: const Text(
          "You won't see their posts or versus, and they can't send you "
          "notifications. You'll also unfollow them. They aren't told.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Block')),
        ],
      ),
    );
    return ok ?? false;
  }

  static Future<void> _run(BuildContext context, Future<void> Function() op, String done,
      String fallback) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await op();
      messenger.showSnackBar(SnackBar(content: Text(done), behavior: SnackBarBehavior.floating));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(userMessage(e, fallback: fallback)),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }
}
