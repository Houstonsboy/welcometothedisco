// test/spotify_playback_feedback_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:welcometothedisco/services/token_storage_service.dart';
import 'package:welcometothedisco/widgets/spotify_playback_feedback.dart';

const _hint = 'Open Spotify on a phone, speaker, or desktop, then try again.';

Future<void> _failPlayback(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showSpotifyPlaybackFailure(context, _hint),
          child: const Text('play'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('play'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('without a Spotify session it offers Reconnect, not the device hint',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    TokenStorageService.currentUid = () => 'not-connected';

    await _failPlayback(tester);

    expect(find.text("Spotify isn't connected."), findsOneWidget);
    expect(find.text('Reconnect'), findsOneWidget);
    expect(find.text(_hint), findsNothing);
  });

  testWidgets('with a Spotify session it shows the device hint', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'spotify_access_token_connected': 'token'});
    TokenStorageService.currentUid = () => 'connected';

    await _failPlayback(tester);

    expect(find.text(_hint), findsOneWidget);
    expect(find.text('Reconnect'), findsNothing);
  });
}
