import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shard/shard.dart';

import 'helpers.dart';

class _User extends FutureShard<String> {
  _User(this.id, this.cache, {this.gate});

  final String id;
  final TestCache cache;
  final Completer<void>? gate;
  int builds = 0;

  @override
  CacheService get cacheService => cache;

  @override
  Future<String> build() async {
    builds++;
    await gate?.future;
    return 'user-$id#$builds';
  }
}

class _KeyedUser extends _User {
  _KeyedUser(super.id, super.cache);

  @override
  String get cacheKey => 'user_$id';
}

class _SuperKeyedUser extends _User {
  _SuperKeyedUser(super.id, super.cache);

  @override
  String get cacheKey => '${super.cacheKey}_$id';
}

/// An explicit key equal to the default one is still an explicit choice.
class _LiteralKeyUser extends _User {
  _LiteralKeyUser(super.id, super.cache);

  @override
  String get cacheKey => '_LiteralKeyUser';
}

class _Ticks extends StreamShard<int> {
  _Ticks(this.source);

  Stream<int> Function() source;

  @override
  Stream<int> build() => source();
}

class _Repo with CacheMixin {
  _Repo(this.cacheService);

  @override
  final CacheService cacheService;
}

class _Limiter extends Shard<int> {
  _Limiter() : super(0);

  void later(void Function() callback) =>
      debounce('d', callback, duration: Duration.zero);
  bool limited(Duration duration) => throttle('t', () {}, duration: duration);
}

void main() {
  group('FutureShard cache', () {
    test('is not shared between instances without a cacheKey', () async {
      final cache = TestCache();
      final a = _User('A', cache)..onInit();
      await pumpEventQueue();
      final b = _User('B', cache)..onInit();
      await pumpEventQueue();
      expect(a.state.dataOrNull, 'user-A#1');
      expect(b.state.dataOrNull, 'user-B#1');
      expect(cache.entries, isEmpty);
    });

    test('works with any overridden cacheKey', () async {
      for (final create in [
        _KeyedUser.new,
        _SuperKeyedUser.new,
        _LiteralKeyUser.new,
      ]) {
        final cache = TestCache();
        create('A', cache).onInit();
        await pumpEventQueue();
        expect(cache.entries, hasLength(1));
        final second = create('A', cache)..onInit();
        await pumpEventQueue();
        expect(second.builds, 0);
        expect(second.state.dataOrNull, 'user-A#1');
      }
    });

    test('keeps the fresh entry when the delete is slow', () async {
      final cache = TestCache();
      final shard = _KeyedUser('A', cache)..onInit();
      await pumpEventQueue();
      cache.deleteGate = Completer();
      shard.refresh();
      await pumpEventQueue();
      cache.deleteGate!.complete();
      await pumpEventQueue();
      expect(shard.state.dataOrNull, 'user-A#2');
      expect(cache.entries['user_A']?.data, 'user-A#2');
    });
  });

  test('refresh during the initial fetch does not build twice', () async {
    final gate = Completer<void>();
    final shard = _User('A', TestCache(), gate: gate)..onInit();
    await pumpEventQueue();
    shard.refresh();
    await pumpEventQueue();
    expect(shard.builds, 1);
    gate.complete();
    await pumpEventQueue();
    shard.refresh();
    await pumpEventQueue();
    expect(shard.builds, 2);
  });

  test('StreamShard turns a throwing build into AsyncError', () async {
    final shard = _Ticks(() => throw StateError('no stream'))..onInit();
    expect(shard.state.errorOrNull, isStateError);

    shard
      ..source = (() => Stream.value(1))
      ..refresh();
    await pumpEventQueue();
    expect(shard.state.dataOrNull, 1);
    shard.dispose();
  });

  test('CacheMixin keeps the fetcher error if the fallback fails', () {
    final repo = _Repo(TestCache()..readError = StateError('cache'));
    expect(
      repo.resolve<int>(
        key: 'k',
        fetcher: () async => throw ArgumentError('api'),
        onErrorReturnOldCache: true,
      ),
      throwsArgumentError,
    );
  });

  test('debounce runs normally but not after dispose', () async {
    var runs = 0;
    final shard = _Limiter()..later(() => runs++);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(runs, 1);
    shard
      ..dispose()
      ..later(() => runs++);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(runs, 1);
  });

  test('throttle uses a changed duration once idle', () async {
    final shard = _Limiter();
    expect(shard.limited(const Duration(milliseconds: 1)), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(shard.limited(const Duration(hours: 1)), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(shard.limited(const Duration(hours: 1)), isFalse);
    shard.dispose();
  });
}
