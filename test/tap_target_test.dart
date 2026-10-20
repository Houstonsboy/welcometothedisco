// test/tap_target_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:welcometothedisco/BottomNavBar.dart';
import 'package:welcometothedisco/widgets/tap_target.dart';

void main() {
  testWidgets('a small icon gets a 48 dp hit area and a screen-reader label', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: TapTarget(
            label: 'Share result',
            onTap: () => taps++,
            child: const SizedBox(width: 24, height: 24, child: Icon(Icons.ios_share)),
          ),
        ),
      ),
    ));

    final size = tester.getSize(find.byType(TapTarget));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));

    // A tap near the corner, outside the 24 px icon, still counts.
    final rect = tester.getRect(find.byType(TapTarget));
    await tester.tapAt(rect.topLeft + const Offset(4, 4));
    expect(taps, 1);

    expect(find.bySemanticsLabel('Share result'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('bottom tabs are labelled, selectable and large enough', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        bottomNavigationBar: BottomNavBar(selectedIndex: 1, onTap: (_) {}),
      ),
    ));

    for (final label in ['Posts tab', 'Versus tab', 'Friends tab']) {
      expect(find.bySemanticsLabel(label), findsOneWidget);
    }
    expect(
      tester.getSemantics(find.bySemanticsLabel('Versus tab')),
      matchesSemantics(label: 'Versus tab', isButton: true, isSelected: true, hasSelectedState: true),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
