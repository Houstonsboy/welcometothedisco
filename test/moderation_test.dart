// test/moderation_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:welcometothedisco/services/moderation_service.dart';

void main() {
  final m = Moderation.fromMap({
    'blocked': ['mallory'],
    'hidden_posts': ['p1'],
    'hidden_versus': ['v1'],
  });

  test('reported posts and posts by blocked users are hidden', () {
    expect(m.hidesPost('p1', 'alice'), isTrue);
    expect(m.hidesPost('p2', 'mallory'), isTrue);
    expect(m.hidesPost('p2', 'alice'), isFalse);
  });

  test('reported versus and versus involving a blocked user are hidden', () {
    expect(m.hidesVersus('v1', ['alice']), isTrue);
    expect(m.hidesVersus('v2', ['alice', 'mallory']), isTrue); // blocked collaborator
    expect(m.hidesVersus('v2', ['alice', 'bob']), isFalse);
  });

  test('a missing or malformed moderation doc hides nothing', () {
    for (final doc in [null, <String, dynamic>{}, {'blocked': 'mallory', 'hidden_posts': [1, null]}]) {
      final empty = Moderation.fromMap(doc);
      expect(empty.hidesPost('p1', 'mallory'), isFalse);
      expect(empty.hidesVersus('v1', ['mallory']), isFalse);
    }
  });

  test('report reasons match the values firestore.rules accepts', () {
    expect(ReportReason.values.map((r) => r.code),
        ['spam', 'harassment', 'hate', 'sexual', 'violence', 'impersonation', 'other']);
  });
}
