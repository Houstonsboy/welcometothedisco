import 'package:flutter/material.dart';

/// "Show more" at the end of a paginated list. [onPressed] null shows a
/// spinner (a page is loading) and disables the button.
class ShowMoreButton extends StatelessWidget {
  const ShowMoreButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: Colors.white.withValues(alpha: 0.85),
            minimumSize: const Size(120, 44),
          ),
          child: onPressed == null
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
                )
              : const Text('Show more'),
        ),
      ),
    );
  }
}
