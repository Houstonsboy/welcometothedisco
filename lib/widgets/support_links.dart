import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:welcometothedisco/config/support_config.dart';

/// "Contact support" and (once hosted) "Privacy policy" links for the profile
/// screen. Both stores require a reachable privacy policy and a way to contact
/// the developer.
class SupportLinks extends StatelessWidget {
  const SupportLinks({super.key});

  Future<void> _contactSupport(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri(
      scheme: 'mailto',
      path: SupportConfig.supportEmail,
      query: 'subject=${Uri.encodeComponent('Welcome to the Disco support')}',
    );
    var opened = false;
    try {
      opened = await launchUrl(uri);
    } catch (_) {}
    if (opened) return;
    // No mail app: show the address and copy it.
    await Clipboard.setData(const ClipboardData(text: SupportConfig.supportEmail));
    messenger.showSnackBar(const SnackBar(
      content: Text('Email us at ${SupportConfig.supportEmail} (copied).'),
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final style = TextButton.styleFrom(foregroundColor: Colors.white.withValues(alpha: 0.75));
    const policyUrl = SupportConfig.privacyPolicyUrl;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      children: [
        TextButton(
          style: style,
          onPressed: () => _contactSupport(context),
          child: const Text('Contact support'),
        ),
        if (policyUrl != null)
          TextButton(
            style: style,
            onPressed: () => launchUrl(Uri.parse(policyUrl), mode: LaunchMode.externalApplication),
            child: const Text('Privacy policy'),
          ),
      ],
    );
  }
}
