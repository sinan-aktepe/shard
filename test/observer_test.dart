import 'package:flutter_test/flutter_test.dart';
import 'package:shard/shard.dart';

class _Recorder extends ShardObserver {
  final changes = <(Object?, Object?)>[];
  final errors = <(Object, StackTrace?)>[];

  @override
  void onChange<T>(Shard<T> shard, T previousState, T currentState) =>
      changes.add((previousState, currentState));

  @override
  void onError<T>(Shard<T> shard, Object error, StackTrace? stackTrace) =>
      errors.add((error, stackTrace));
}

class _Silent extends ShardObserver {}

class _Counter extends Shard<int> {
  _Counter() : super(0);

  void increment() => emit(state + 1);
  void report(Object error, [StackTrace? stackTrace]) =>
      addError(error, stackTrace);
}

void main() {
  tearDown(() => Shard.observer = null);

  test('receives the previous and the new state of every shard', () {
    final observer = _Recorder();
    Shard.observer = observer;
    final a = _Counter(), b = _Counter();
    a.increment();
    a.increment();
    b.increment();
    expect(observer.changes, [(0, 1), (1, 2), (0, 1)]);
  });

  test('receives errors with their stack trace', () {
    final observer = _Recorder();
    Shard.observer = observer;
    final stackTrace = StackTrace.current;
    _Counter().report('boom', stackTrace);
    expect(observer.errors, [('boom', stackTrace)]);
  });

  test('can be swapped at any time', () {
    final first = _Recorder(), second = _Recorder();
    final shard = _Counter();
    Shard.observer = first;
    shard.increment();
    Shard.observer = second;
    shard.increment();
    expect(first.changes, [(0, 1)]);
    expect(second.changes, [(1, 2)]);
  });

  test('is optional, and so are its methods', () {
    final shard = _Counter()
      ..increment()
      ..report('boom');
    Shard.observer = _Silent();
    shard
      ..increment()
      ..report('boom');
    expect(shard.state, 2);
  });
}
