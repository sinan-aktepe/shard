import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shard/shard.dart';

import 'helpers.dart';

class _Nullable extends Shard<int?> {
  _Nullable() : super(null);

  void set(int? value) => emit(value);
}

Widget _text(BuildContext context, Object? value) => Text('$value');

void main() {
  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    Directionality(textDirection: TextDirection.ltr, child: child),
  );

  testWidgets('ShardProvider.value follows a new instance', (tester) async {
    final a = Counter(1), b = Counter(2);
    Widget tree(Counter shard) => ShardProvider<Counter>.value(
      value: shard,
      child: Column(
        children: [
          const ShardBuilder<Counter, int>(builder: _text),
          ShardSelector<Counter, int, int>(
            selector: (s) => s * 10,
            builder: _text,
          ),
        ],
      ),
    );
    await show(tester, tree(a));
    await show(tester, tree(b));
    expect(find.text('2'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);

    b.set(3);
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
  });

  testWidgets('ShardProvider keeps and disposes a created shard', (
    tester,
  ) async {
    final created = <Counter>[];
    Widget tree() => ShardProvider<Counter>(
      create: () {
        created.add(Counter(1));
        return created.last;
      },
      child: const ShardBuilder<Counter, int>(builder: _text),
    );
    await show(tester, tree());
    await show(tester, tree());
    expect(created, hasLength(1));
    await show(tester, const SizedBox());
    expect(created.single.isDisposed, isTrue);
  });

  testWidgets('the shard parameter follows a new instance', (tester) async {
    final a = Counter(1), b = Counter(2);
    Widget tree(Counter shard) => Column(
      children: [
        ShardBuilder<Counter, int>(shard: shard, builder: _text),
        ShardSelector<Counter, int, int>(
          shard: shard,
          selector: (s) => s * 10,
          builder: _text,
        ),
      ],
    );
    await show(tester, tree(a));
    await show(tester, tree(b));
    expect(find.text('2'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);

    a.set(9); // No longer listened to.
    b.set(3);
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
  });

  testWidgets('ShardBuilder handles a null previous state', (tester) async {
    final shard = _Nullable();
    final calls = <(int?, int?)>[];
    await show(
      tester,
      ShardBuilder<_Nullable, int?>(
        shard: shard,
        buildWhen: (_, _) => true,
        listenWhen: (_, _) => true,
        listener: (prev, curr) => calls.add((prev, curr)),
        builder: _text,
      ),
    );
    shard.set(1);
    await tester.pump();
    expect(calls, [(null, 1)]);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('listener gets the right previous state after it emits', (
    tester,
  ) async {
    final shard = Counter();
    final calls = <(int, int)>[];
    await show(
      tester,
      ShardBuilder<Counter, int>(
        shard: shard,
        listener: (prev, curr) {
          calls.add((prev, curr));
          if (curr == 1) shard.set(2);
        },
        builder: _text,
      ),
    );
    shard
      ..set(1)
      ..set(3);
    await tester.pump();
    expect(calls, [(0, 1), (1, 2), (2, 3)]);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('ShardSelector builds with a null value', (tester) async {
    await show(
      tester,
      ShardSelector<_Nullable, int?, int?>(
        shard: _Nullable(),
        selector: (s) => s,
        builder: _text,
      ),
    );
    expect(find.text('null'), findsOneWidget);
  });

  testWidgets('ShardSelector uses a changed selector', (tester) async {
    final shard = Counter(1);
    Widget tree(int offset) => ShardSelector<Counter, int, int>(
      shard: shard,
      selector: (s) => s + offset,
      builder: _text,
    );
    await show(tester, tree(1));
    await show(tester, tree(5));
    expect(find.text('6'), findsOneWidget);
  });
}
