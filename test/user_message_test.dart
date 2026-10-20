// test/user_message_test.dart
import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:welcometothedisco/services/firebase_service.dart';
import 'package:welcometothedisco/utils/user_message.dart';

const _fallback = "Couldn't do that. Please try again.";
String _msg(Object e) => userMessage(e, fallback: _fallback);

void main() {
  test('app-written messages pass through', () {
    expect(_msg('No account found for this Google email.'), 'No account found for this Google email.');
    expect(_msg(UsernameTakenException('alice')), 'The username "alice" is already taken.');
    expect(_msg(Exception('This versus is no longer open to join')),
        'This versus is no longer open to join');
  });

  test('network failures get plain wording', () {
    expect(_msg(const SocketException('Failed host lookup')), contains("offline"));
    expect(_msg(TimeoutException('slow')), contains("offline"));
    expect(_msg(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')), contains("offline"));
  });

  test('known Firebase codes are explained, unknown ones fall back', () {
    expect(_msg(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')),
        "You don't have permission to do that.");
    expect(_msg(FirebaseException(plugin: 'cloud_firestore', code: 'internal', message: 'stack...')),
        _fallback);
  });

  test('anything else falls back instead of leaking internals', () {
    expect(_msg(StateError('Bad state: no element')), _fallback);
    expect(_msg(const FormatException('Unexpected character')), _fallback);
    expect(_msg(Exception()), _fallback);
  });
}
