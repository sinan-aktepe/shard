import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shard/shard.dart';

import 'helpers.dart';

class _Name extends Shard<String> {
  _Name() : super('shard');
}

void main() {
  /// Pumps [providers] and returns a context below them.
  Future<BuildContext> below(
    WidgetTester tester,
    List<SingleChildShardProvider> providers, {
    void Function()? onBuild,
  }) async {
    late BuildContext context;
    await tester.pumpWidget(
      MultiShardProvider(
        providers: providers,
        child: Builder(
          builder: (c) {
            onBuild?.call();
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    return context;
  }

  group('MultiShardProvider', () {
    testWidgets('provides every shard to its child', (tester) async {
      final context = await below(tester, [
        ShardProvider<Counter>(create: () => Counter(1)),
        ShardProvider<_Name>(create: _Name.new),
      ]);
      expect(context.read<Counter>().state, 1);
      expect(context.read<_Name>().state, 'shard');
    });

    testWidgets('shows its child without any provider', (tester) async {
      await below(tester, []);
      expect(find.byType(SizedBox), findsOneWidget);
    });

    testWidgets('disposes created shards but not .value shards', (
      tester,
    ) async {
      final mine = _Name();
      addTearDown(mine.dispose);
      final context = await below(tester, [
        ShardProvider<Counter>(create: Counter.new),
        ShardProvider<_Name>.value(value: mine),
      ]);
      final created = context.read<Counter>();
      expect(context.read<_Name>(), same(mine));

      await tester.pumpWidget(const SizedBox());
      expect(created.isDisposed, isTrue);
      expect(mine.isDisposed, isFalse);
    });
  });

  group('context.read', () {
    testWidgets('does not rebuild the caller when the state changes', (
      tester,
    ) async {
      var builds = 0;
      final context = await below(tester, [
        ShardProvider<Counter>(create: Counter.new),
      ], onBuild: () => builds++);
      context.read<Counter>().set(5);
      await tester.pump();
      expect(context.read<Counter>().state, 5);
      expect(builds, 1);
    });

    testWidgets('names the missing shard when there is no provider', (
      tester,
    ) async {
      final context = await below(tester, []);
      expect(
        () => context.read<Counter>(),
        throwsA(
          isA<AssertionError>().having(
            (e) => e.message,
            'message',
            contains('Counter'),
          ),
        ),
      );
    });
  });
}
