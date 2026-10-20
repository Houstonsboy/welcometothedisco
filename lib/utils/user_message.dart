import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:welcometothedisco/services/firebase_service.dart';

/// Turns a caught error into something to show the user.
///
/// Messages the app writes for users pass through: strings thrown by
/// AuthService, UsernameTakenException, and `Exception('...')` messages from
/// FirebaseService ("This versus is no longer open to join"), minus the
/// "Exception: " prefix. Common Firebase and network failures get plain
/// wording; anything else (stack traces, plugin internals) becomes
/// [fallback], and the raw error is logged so it isn't lost.
String userMessage(Object error, {required String fallback}) {
  debugPrint('[userMessage] $error');

  if (error is String && error.trim().isNotEmpty) return error;
  if (error is UsernameTakenException) return error.toString();

  if (error is SocketException || error is TimeoutException) {
    return "You're offline or the connection is slow. Try again.";
  }
  if (error is FirebaseException) {
    switch (error.code) {
      case 'unavailable':
      case 'deadline-exceeded':
        return "You're offline or the connection is slow. Try again.";
      case 'permission-denied':
        return "You don't have permission to do that.";
      case 'not-found':
        return 'That no longer exists.';
    }
    return fallback;
  }

  const prefix = 'Exception: ';
  final text = error.toString();
  if (error is Exception && text.startsWith(prefix) && text.length > prefix.length) {
    return text.substring(prefix.length);
  }
  return fallback;
}
