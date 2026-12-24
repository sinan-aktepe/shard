import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shard/shard.dart';
import 'package:shard/shard_test.dart';

const _stored = '{"__shard_v":1,"__shard_p":"42"}';
const _loadDelay = Duration(milliseconds: 50);
const _settle = Duration(seconds: 2);

class _Counter extends SimplePersistentShard<int> {
  _Counter({super.storage, super.storageFactory, super.flushOnPause})
    : super(0, serializer: const IntSerializer());

  @override
  String get persistenceKey => 'k';

  void set(int v) => emit(v);
}

typedef _Items = ({String status, List<String> items});

/// Emits non-persisted fields around loading, as the class docs suggest.
class _ItemsShard extends PersistentShard<_Items, List<String>> {
  _ItemsShard(StateStorage storage)
    : super(
        (status: 'initial', items: const []),
        storage: storage,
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
  void onLoadComplete(List<String>? data) => emit((
    status: 'loaded',
    items: [...?data, if (changedDuringLoad) ...state.items],
  ));

  @override
  void onLoadError(Object error, StackTrace? stackTrace) {
    super.onLoadError(error, stackTrace);
    emit((status: 'error', items: state.items));
  }

  void setStatus(String status) => emit((status: status, items: state.items));
  void add(String item) =>
      emit((status: state.status, items: [...state.items, item]));
}

String? _payload(FakeStateStorage storage) {
  final raw = storage.rawValue('k');
  return raw == null ? null : (jsonDecode(raw) as Map)['__shard_p'] as String;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  FakeStateStorage slowStorage([String value = _stored]) =>
      FakeStateStorage(initialData: {'k': value})..loadDelay = _loadDelay;

  test('dispose while loading leaves stored data untouched', () {
    fakeAsync((async) {
      final storage = slowStorage();
      _Counter(storage: storage)
        ..onInit()
        ..dispose();
      async.elapse(_settle);
      expect(storage.rawValue('k'), _stored);
    });
  });

  test('pause while loading leaves stored data untouched', () {
    fakeAsync((async) {
      final storage = slowStorage();
      final shard = _Counter(storage: storage, flushOnPause: true)..onInit();
      WidgetsBinding.instance
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
      async.flushMicrotasks();
      expect(storage.saveCount, 0);
      async.elapse(_settle);
      expect(shard.state, 42);
      shard.dispose();
      async.flushMicrotasks();
      expect(storage.rawValue('k'), _stored);
    });
  });

  test('a failed load never overwrites the unreadable data', () {
    fakeAsync((async) {
      final storage = FakeStateStorage(initialData: {'k': 'not json'});
      // onLoadError emits an error status, which must not trigger a save.
      final shard = _ItemsShard(storage)..onInit();
      async.elapse(_settle);
      expect(shard.state.status, 'error');
      shard.dispose();
      async.elapse(_settle);
      expect(storage.rawValue('k'), 'not json');
    });
  });

  test('a real change after a failed load is still saved', () {
    fakeAsync((async) {
      final storage = FakeStateStorage(initialData: {'k': 'not json'});
      final shard = _ItemsShard(storage)..onInit();
      async.elapse(_settle);
      shard
        ..add('a')
        ..dispose();
      async.elapse(_settle);
      expect(_payload(storage), '["a"]');
    });
  });

  test('dispose after clearPersistence does not recreate the key', () {
    fakeAsync((async) {
      final storage = FakeStateStorage(initialData: {'k': _stored});
      final shard = _Counter(storage: storage)..onInit();
      async.elapse(_settle);
      expect(shard.state, 42);
      shard
        ..clearPersistence()
        ..dispose();
      async.elapse(_settle);
      expect(storage.hasKey('k'), isFalse);
    });
  });

  test('a change after clearPersistence is saved again', () {
    fakeAsync((async) {
      final storage = FakeStateStorage(initialData: {'k': _stored});
      final shard = _Counter(storage: storage)..onInit();
      async.elapse(_settle);
      shard
        ..clearPersistence()
        ..set(7);
      async.elapse(_settle);
      expect(_payload(storage), '7');
      shard.dispose();
    });
  });

  test('a change made while loading wins and is saved', () {
    fakeAsync((async) {
      final storage = slowStorage();
      final shard = _Counter(storage: storage)..onInit();
      shard.set(7);
      async.elapse(_settle);
      expect(shard.state, 7);
      expect(_payload(storage), '7');
      shard.dispose();
    });
  });

  test('a change made while loading survives a load slower than debounce', () {
    fakeAsync((async) {
      final storage = slowStorage()..loadDelay = const Duration(seconds: 1);
      final shard = _Counter(storage: storage)..onInit();
      shard.set(7);
      async.elapse(const Duration(milliseconds: 900));
      expect(storage.rawValue('k'), _stored); // not written mid-load
      async.elapse(_settle);
      expect(shard.state, 7);
      expect(_payload(storage), '7');
      shard.dispose();
    });
  });

  test('a change made before storageFactory resolves wins and is saved', () {
    fakeAsync((async) {
      final storage = FakeStateStorage(initialData: {'k': _stored});
      final ready = Completer<StateStorage>();
      final shard = _Counter(storageFactory: () => ready.future)..onInit();
      shard.set(7);
      async.elapse(_settle);
      ready.complete(storage);
      async.elapse(_settle);
      expect(shard.state, 7);
      expect(_payload(storage), '7');
      shard.dispose();
    });
  });

  test('non-persisted changes while loading do not discard stored data', () {
    fakeAsync((async) {
      final storage = slowStorage('["a"]');
      final shard = _ItemsShard(storage)..onInit();
      shard.setStatus('loading');
      async.elapse(_settle);
      expect(shard.state.status, 'loaded');
      expect(shard.state.items, ['a']);
      shard.dispose();
    });
  });

  test('onLoadComplete can merge a change made while loading', () {
    fakeAsync((async) {
      final storage = slowStorage('["a"]');
      final shard = _ItemsShard(storage)..onInit();
      shard.add('b');
      async.elapse(_settle);
      expect(shard.state.items, ['a', 'b']);
      expect(_payload(storage), '["a","b"]');
      shard.dispose();
    });
  });
}
