import 'package:flutter/widgets.dart';

/// A [StreamBuilder] that creates its stream once, when first built, instead of
/// taking a stream expression that's re-evaluated on every rebuild.
///
/// `StreamBuilder(stream: FirebaseService.someStream())` inside a build method
/// makes a new Firestore listener each time the parent rebuilds (a tab tap, a
/// keystroke, an animation): the old one is torn down, the new one re-reads
/// the documents (billed) and the builder briefly sees no data. Pass the
/// factory instead; give this widget a [Key] built from whatever the stream
/// depends on (e.g. `ValueKey(postId)`) so a different input gets a new stream.
class OnceStreamBuilder<T> extends StatefulWidget {
  const OnceStreamBuilder({super.key, required this.create, required this.builder});

  final Stream<T> Function() create;
  final AsyncWidgetBuilder<T> builder;

  @override
  State<OnceStreamBuilder<T>> createState() => _OnceStreamBuilderState<T>();
}

class _OnceStreamBuilderState<T> extends State<OnceStreamBuilder<T>> {
  late final Stream<T> _stream = widget.create();

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<T>(stream: _stream, builder: widget.builder);
}

/// The [Future] counterpart of [OnceStreamBuilder]: runs [create] once per
/// widget instance instead of on every rebuild.
class OnceFutureBuilder<T> extends StatefulWidget {
  const OnceFutureBuilder({super.key, required this.create, required this.builder});

  final Future<T> Function() create;
  final AsyncWidgetBuilder<T> builder;

  @override
  State<OnceFutureBuilder<T>> createState() => _OnceFutureBuilderState<T>();
}

class _OnceFutureBuilderState<T> extends State<OnceFutureBuilder<T>> {
  late final Future<T> _future = widget.create();

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<T>(future: _future, builder: widget.builder);
}
