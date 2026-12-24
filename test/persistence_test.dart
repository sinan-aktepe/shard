import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shard/shard.dart';

import 'helpers.dart';

class _Counter extends SimplePersistentShard<int> {
  _Counter({
    super.storage,
    super.storageFactory,
    super.autoSave,
    super.autoLoad,
    super.debounceDuration = Duration.zero,
  }) : super(0, serializer: const IntSerializer());

  @override
  String get persistenceKey => 'k';

  void set(int value) => emit(value);
}

typedef _Items = ({String status, List<String> items});

/// Emits non-persisted fields around loading, as the class docs suggest.
class _ItemsShard extends PersistentShard<_Items, List<String>> {
  _ItemsShard(StateStorage storage)
    : super(
        (status: 'initial', items: const []),
        storage: storage,
        debounceDuration: Duration.zero,
        serializer: stateSerializer<List<String>>(
          fromJson: (json) => (json as List).cast<String>(),
          toJson: (items) => items,
        ),
      );

  @override
  String get persistenceKey => 'k';

  @override
  List<String> toPersistence(_Items state) => state.items;

  @override
  void onLoadComplete(List<String>? data) =>
      emit((status: 'loaded', items: [...?data, ...state.items]));

  @override
  void onLoadError(Object error, StackTrace? stackTrace) {
    super.onLoadError(error, stackTrace);
    emit((status: 'error', items: state.items));
  }

  void setStatus(String status) => emit((status: status, items: state.items));
  void add(String item) =>
      emit((status: state.status, items: [...state.items, item]));
}

/// Lets zero-duration debounce timers and the save queue finish.
Future<void> settle() async {
  for (var i = 0; i < 3; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await pumpEventQueue();
  }
}

void main() {
  const never = Duration(hours: 1);

  test('loads, saves changes and does not rewrite loaded data', () async {
    final storage = TestStorage('42');
    final shard = _Counter(storage: storage)..onInit();
    await settle();
    expect(shard.state, 42);
    expect(storage.saves, 0);

    shard.set(43);
    await settle();
    expect(storage.value, '43');
    shard.dispose();
    await settle();
    expect(storage.saves, 1);
  });

  group('dispose', () {
    test('saves a change still waiting for the debounce', () async {
      final storage = TestStorage('1');
      final shard = _Counter(storage: storage, debounceDuration: never)
        ..onInit();
      await settle();
      shard
        ..set(5)
        ..dispose();
      await settle();
      expect(storage.value, '5');
    });

    test('does not save when autoSave is off', () async {
      final storage = TestStorage('1');
      final shard = _Counter(storage: storage, autoSave: false)..onInit();
      await settle();
      shard
        ..set(5)
        ..dispose();
      await settle();
      expect(storage.value, '1');
    });

    test('while loading leaves stored data untouched', () async {
      final storage = TestStorage('42')..loadGate = Completer();
      _Counter(storage: storage)
        ..onInit()
        ..dispose();
      await settle();
      storage.loadGate!.complete();
      await settle();
      expect(storage.value, '42');
      expect(storage.saves, 0);
    });

    test('writes nothing when the state was never changed', () async {
      final storage = TestStorage();
      final shard = _Counter(storage: storage)..onInit();
      await settle();
      shard.dispose();
      await settle();
      expect(storage.saves, 0);
    });
  });

  group('failed load', () {
    test('never overwrites the unreadable data by itself', () async {
      final storage = TestStorage('not json');
      final shard = _ItemsShard(storage)..onInit();
      await settle();
      expect(shard.state.status, 'error');
      shard.dispose();
      await settle();
      expect(storage.value, 'not json');
    });

    test('still saves a real change afterwards', () async {
      final storage = TestStorage('not json');
      final shard = _ItemsShard(storage)..onInit();
      await settle();
      shard.add('a');
      await settle();
      expect(storage.value, '["a"]');
      shard.dispose();
    });
  });

  group('change made while loading', () {
    test('wins and is saved, but only after loading', () async {
      final storage = TestStorage('42')..loadGate = Completer();
      final shard = _Counter(storage: storage)
        ..onInit()
        ..set(7);
      await settle();
      expect(storage.value, '42');
      storage.loadGate!.complete();
      await settle();
      expect(shard.state, 7);
      expect(storage.value, '7');
      shard.dispose();
    });

    test('wins when made before storageFactory resolves', () async {
      final storage = TestStorage('42');
      final ready = Completer<StateStorage>();
      final shard = _Counter(storageFactory: () => ready.future)
        ..onInit()
        ..set(7);
      await settle();
      ready.complete(storage);
      await settle();
      expect(shard.state, 7);
      expect(storage.value, '7');
      shard.dispose();
    });

    test('does not discard stored data if it is not persisted', () async {
      final storage = TestStorage('["a"]')..loadGate = Completer();
      final shard = _ItemsShard(storage)
        ..onInit()
        ..setStatus('loading');
      storage.loadGate!.complete();
      await settle();
      expect(shard.state.items, ['a']);
      expect(storage.value, '["a"]');
      shard.dispose();
    });

    test('can be merged in onLoadComplete', () async {
      final storage = TestStorage('["a"]')..loadGate = Completer();
      final shard = _ItemsShard(storage)
        ..onInit()
        ..add('b');
      storage.loadGate!.complete();
      await settle();
      expect(shard.state.items, ['a', 'b']);
      expect(storage.value, '["a","b"]');
      shard.dispose();
    });
  });

  group('retry', () {
    test('completes after loading has finished', () async {
      final storage = TestStorage('42')..loadError = StateError('offline');
      final shard = _Counter(storage: storage)..onInit();
      await settle();
      storage
        ..loadError = null
        ..loadGate = Completer();
      Timer(const Duration(milliseconds: 5), storage.loadGate!.complete);
      await shard.retry();
      expect(shard.state, 42);
      shard.dispose();
    });

    test('recovers from a failing storageFactory', () async {
      var calls = 0;
      final shard = _Counter(
        storageFactory: () async =>
            calls++ == 0 ? throw StateError('x') : TestStorage('42'),
      )..onInit();
      await settle();
      expect(shard.state, 0);
      await shard.retry();
      expect(shard.state, 42);
      shard.dispose();
    });

    test('loads even when autoLoad is off', () async {
      final shard = _Counter(storage: TestStorage('42'), autoLoad: false)
        ..onInit();
      await settle();
      expect(shard.state, 0);
      await shard.retry();
      expect(shard.state, 42);
      shard.dispose();
    });
  });
}
