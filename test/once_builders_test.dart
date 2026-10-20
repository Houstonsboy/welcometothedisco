// test/once_builders_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:welcometothedisco/widgets/once_builders.dart';

/// Rebuilds its child whenever [rebuild] is called, like a parent's setState.
class _Host extends StatefulWidget {
  const _Host({required this.child});
  final Widget Function(int generation) child;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int generation = 0;
  void rebuild() => setState(() => generation++);

  @override
  Widget build(BuildContext context) =>
      Directionality(textDirection: TextDirection.ltr, child: widget.child(generation));
}

void main() {
  testWidgets('OnceStreamBuilder subscribes once across parent rebuilds', (tester) async {
    var created = 0;
    final controller = StreamController<int>.broadcast();
    await tester.pumpWidget(_Host(
      child: (_) => OnceStreamBuilder<int>(
        create: () {
          created++;
          return controller.stream;
        },
        builder: (_, snap) => Text('${snap.data}'),
      ),
    ));
    controller.add(7);
    await tester.pump();

    final host = tester.state<_HostState>(find.byType(_Host));
    for (var i = 0; i < 3; i++) {
      host.rebuild();
      await tester.pump();
    }

    expect(created, 1);
    expect(find.text('7'), findsOneWidget); // data survived the rebuilds
    await controller.close();
  });

  testWidgets('a new key creates a new stream', (tester) async {
    final createdFor = <int>[];
    await tester.pumpWidget(_Host(
      child: (generation) => OnceStreamBuilder<int>(
        key: ValueKey(generation ~/ 2), // input changes every second rebuild
        create: () {
          createdFor.add(generation);
          return const Stream.empty();
        },
        builder: (_, __) => const SizedBox(),
      ),
    ));
    final host = tester.state<_HostState>(find.byType(_Host));
    for (var i = 0; i < 3; i++) {
      host.rebuild();
      await tester.pump();
    }
    expect(createdFor, [0, 2]);
  });

  testWidgets('OnceFutureBuilder runs its future once across parent rebuilds', (tester) async {
    var created = 0;
    await tester.pumpWidget(_Host(
      child: (_) => OnceFutureBuilder<String>(
        create: () async {
          created++;
          return 'done';
        },
        builder: (_, snap) => Text(snap.data ?? 'waiting'),
      ),
    ));
    await tester.pump();
    final host = tester.state<_HostState>(find.byType(_Host));
    host.rebuild();
    await tester.pump();

    expect(created, 1);
    expect(find.text('done'), findsOneWidget);
  });
}
