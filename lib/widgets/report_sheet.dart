import 'package:flutter/material.dart';
import 'package:welcometothedisco/services/moderation_service.dart';
import 'package:welcometothedisco/utils/user_message.dart';

/// Bottom sheet for reporting a post, versus or user. On success the report
/// goes to support and a reported post/versus is hidden from the reporter.
Future<void> showReportSheet(
  BuildContext context, {
  required ReportTarget target,
  required String targetId,
  String targetOwnerId = '',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1A1A2E),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _ReportSheet(
      target: target,
      targetId: targetId,
      targetOwnerId: targetOwnerId,
    ),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.target,
    required this.targetId,
    required this.targetOwnerId,
  });

  final ReportTarget target;
  final String targetId;
  final String targetOwnerId;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  ReportReason? _reason;
  final _details = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  String get _what => switch (widget.target) {
        ReportTarget.post => 'post',
        ReportTarget.versus => 'versus',
        ReportTarget.user => 'user',
      };

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ModerationService.report(
        target: widget.target,
        targetId: widget.targetId,
        targetOwnerId: widget.targetOwnerId,
        reason: reason,
        details: _details.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(
        content: Text(widget.target == ReportTarget.user
            ? "Thanks for reporting. We'll review it. You can also block this user."
            : "Thanks for reporting. We'll review it, and you won't see this $_what again."),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      messenger.showSnackBar(SnackBar(
        content: Text(userMessage(e, fallback: "Couldn't send the report. Please try again.")),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = Colors.white.withValues(alpha: 0.6);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Report $_what',
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text("Why are you reporting this? Reports are private.",
                  style: TextStyle(color: muted, fontSize: 13)),
              const SizedBox(height: 8),
              RadioGroup<ReportReason>(
                groupValue: _reason,
                onChanged: (r) => setState(() => _reason = r),
                child: Column(
                  children: [
                    for (final r in ReportReason.values)
                      RadioListTile<ReportReason>(
                        value: r,
                        contentPadding: EdgeInsets.zero,
                        activeColor: Colors.white,
                        title: Text(r.label, style: const TextStyle(color: Colors.white)),
                      ),
                  ],
                ),
              ),
              TextField(
                controller: _details,
                maxLength: 1000,
                maxLines: 3,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Anything else we should know? (optional)',
                  hintStyle: TextStyle(color: muted),
                  counterStyle: TextStyle(color: muted),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _reason == null || _sending ? null : _submit,
                  child: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Send report'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
