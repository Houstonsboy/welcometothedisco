import 'package:flutter/material.dart';

/// Wraps a small tappable visual (an icon in a 24-40 px circle) so it gets a
/// 48x48 dp hit area, the Material/Android minimum (Apple asks for 44 pt), and
/// a screen-reader label, without changing how it looks.
///
/// Bare GestureDetectors around small icons are hard to hit and invisible to
/// TalkBack/VoiceOver: they read as nothing, or as an unlabeled image.
class TapTarget extends StatelessWidget {
  const TapTarget({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.selected,
  });

  /// What the control does, read by screen readers ("Share", "Notifications").
  final String label;
  final VoidCallback? onTap;
  final Widget child;

  /// For toggles and tabs: whether this one is currently selected.
  final bool? selected;

  static const double minSize = 48;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      selected: selected,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: minSize, minHeight: minSize),
          child: Center(widthFactor: 1, heightFactor: 1, child: child),
        ),
      ),
    );
  }
}
