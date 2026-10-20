import 'package:flutter/material.dart';

/// Asks before unfollowing, since the Following button sits where a stray tap
/// lands easily. Uses the platform's dialog style (Cupertino on iOS).
Future<bool> confirmUnfollow(BuildContext context, String username) async {
  final name = username.trim().isEmpty ? 'this user' : username.trim();
  final confirmed = await showAdaptiveDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog.adaptive(
      title: Text('Unfollow $name?'),
      content: const Text('You can follow them again anytime.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Unfollow'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
