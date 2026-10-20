// test/poll_save_feedback_test.dart
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:welcometothedisco/services/firebase_service.dart';
import 'package:welcometothedisco/versus/poll_save_feedback.dart';

class _Screen extends StatefulWidget {
  const _Screen();
  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> with PollSaveFeedback {
  final messages = <String>[];
  @override
  void showVoteMessage(String message) => messages.add(message);
  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  late _ScreenState screen;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(const _Screen());
    screen = tester.state<_ScreenState>(find.byType(_Screen));
  }

  testWidgets('successful saves stay silent', (tester) async {
    await pump(tester);
    screen.reportPollSave(PollSaveResult.saved);
    screen.reportPollSave(PollSaveResult.saved);
    expect(screen.messages, isEmpty);
  });

  testWidgets('the 2-round minimum is explained once', (tester) async {
    await pump(tester);
    screen.reportPollSave(PollSaveResult.tooFewRounds);
    screen.reportPollSave(PollSaveResult.tooFewRounds);
    expect(screen.messages, ['Your vote saves once you have picked 2 rounds.']);
  });

  testWidgets('a failure streak is reported once, then recovery is confirmed', (tester) async {
    await pump(tester);
    screen.reportPollSave(PollSaveResult.failed);
    screen.reportPollSave(PollSaveResult.failed);
    screen.reportPollSave(PollSaveResult.saved);
    screen.reportPollSave(PollSaveResult.saved);
    screen.reportPollSave(PollSaveResult.failed);
    expect(screen.messages, [
      "Couldn't save your vote. It will retry on your next pick.",
      'Vote saved.',
      "Couldn't save your vote. It will retry on your next pick.",
    ]);
  });
}
