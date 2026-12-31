import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shard/shard.dart';
import 'package:shard/src/widgets/default_spinner.dart';

class _Async extends Shard<AsyncValue<String>> {
  _Async() : super(const AsyncLoading());

  void set(AsyncValue<String> value) => emit(value);
}

void main() {
  late _Async shard;

  setUp(() => shard = _Async());
  tearDown(() => shard.dispose());

  // No MaterialApp on purpose: shard must work in any kind of app.
  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    Directionality(textDirection: TextDirection.ltr, child: child),
  );

  AsyncShardBuilder<_Async, String> builder({
    bool showDataOnLoading = true,
    bool provided = false,
  }) => AsyncShardBuilder<_Async, String>(
    shard: provided ? null : shard,
    showDataOnLoading: showDataOnLoading,
    onLoading: (_) => const Text('loading'),
    onData: (_, data) => Text(data),
    onError: (_, error, _) => Text('failed: $error'),
  );

  testWidgets('shows the builder for the current state', (tester) async {
    await show(tester, builder());
    expect(find.text('loading'), findsOneWidget);

    shard.set(const AsyncData('hello'));
    await tester.pump();
    expect(find.text('hello'), findsOneWidget);

    shard.set(const AsyncError('boom'));
    await tester.pump();
    expect(find.text('failed: boom'), findsOneWidget);
  });

  testWidgets('keeps showing the data during a refresh', (tester) async {
    await show(tester, builder());
    shard.set(const AsyncLoading(previousData: 'old'));
    await tester.pump();
    expect(find.text('old'), findsOneWidget);
    expect(find.text('loading'), findsNothing);
  });

  testWidgets('showDataOnLoading: false shows onLoading during a refresh', (
    tester,
  ) async {
    await show(tester, builder(showDataOnLoading: false));
    shard.set(const AsyncLoading(previousData: 'old'));
    await tester.pump();
    expect(find.text('loading'), findsOneWidget);
    expect(find.text('old'), findsNothing);
  });

  testWidgets('finds the shard through ShardProvider', (tester) async {
    shard.set(const AsyncData('provided'));
    await show(
      tester,
      ShardProvider<_Async>.value(value: shard, child: builder(provided: true)),
    );
    expect(find.text('provided'), findsOneWidget);
  });

  group('defaults', () {
    AsyncShardBuilder<_Async, String> defaults() =>
        AsyncShardBuilder(shard: shard, onData: (_, data) => Text(data));

    testWidgets('loading shows a centered 36x36 spinner', (tester) async {
      await show(tester, defaults());
      final spinner = find.byType(DefaultSpinner);
      expect(tester.getSize(spinner), const Size(36, 36));
      expect(
        tester.getCenter(spinner),
        tester.getCenter(find.byType(AsyncShardBuilder<_Async, String>)),
      );
    });

    testWidgets('the spinner turns once per second', (tester) async {
      await show(tester, defaults());
      double turns() => tester
          .widget<RotationTransition>(find.byType(RotationTransition))
          .turns
          .value;
      expect(turns(), 0);
      await tester.pump(const Duration(milliseconds: 250));
      expect(turns(), closeTo(0.25, 0.001));
      await tester.pump(const Duration(seconds: 1));
      expect(turns(), closeTo(0.25, 0.001));
    });

    testWidgets('error shows its text in red', (tester) async {
      await show(tester, defaults());
      shard.set(const AsyncError('boom'));
      await tester.pump();
      final text = tester.widget<Text>(find.text('Error: boom'));
      expect(text.style!.color, const Color(0xFFD32F2F));
    });

    testWidgets('removing the running spinner leaks no ticker', (tester) async {
      await show(tester, defaults());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  });
}
