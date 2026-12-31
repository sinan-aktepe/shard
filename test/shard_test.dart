import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shard/shard.dart';

class _Value extends Shard<int> {
  _Value([super.initialState = 0]);

  final errors = <(Object, StackTrace?)>[];

  void set(int value) => emit(value);
  void force(int value) => emitForce(value);
  void report(Object error, [StackTrace? stackTrace]) =>
      addError(error, stackTrace);

  @override
  void onError(Object error, StackTrace? stackTrace) {
    super.onError(error, stackTrace);
    errors.add((error, stackTrace));
  }
}

class _Tags extends Shard<List<String>> {
  _Tags() : super(const ['a']);

  void set(List<String> tags) => emit(tags);

  @override
  bool stateEquals(List<String> a, List<String> b) => listEquals(a, b);
}

int _notificationsOf(Listenable shard, void Function() act) {
  var count = 0;
  void listener() => count++;
  shard.addListener(listener);
  act();
  shard.removeListener(listener);
  return count;
}

void main() {
  test('starts with the given state', () {
    expect(_Value(7).state, 7);
  });

  test('emit skips an equal state, emitForce does not', () {
    final shard = _Value(5);
    expect(_notificationsOf(shard, () => shard.set(5)), 0);
    expect(_notificationsOf(shard, () => shard.force(5)), 1);
    expect(_notificationsOf(shard, () => shard.set(6)), 1);
    expect(shard.state, 6);
  });

  test('stateEquals decides what counts as equal', () {
    final shard = _Tags();
    expect(_notificationsOf(shard, () => shard.set(['a'])), 0);
    expect(_notificationsOf(shard, () => shard.set(['a', 'b'])), 1);
  });

  test('emit and addError after dispose do nothing and do not throw', () {
    final shard = _Value();
    expect(shard.isDisposed, isFalse);
    shard.dispose();
    expect(shard.isDisposed, isTrue);
    shard
      ..set(1)
      ..force(2)
      ..report('late');
    expect(shard.state, 0);
    expect(shard.errors, isEmpty);
  });

  test('addError calls onError with the error and stack trace', () {
    final shard = _Value();
    final stackTrace = StackTrace.current;
    shard.report('boom', stackTrace);
    expect(shard.errors, [('boom', stackTrace)]);
  });
}
