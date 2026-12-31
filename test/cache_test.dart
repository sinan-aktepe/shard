import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shard/shard.dart';

import 'helpers.dart';

CacheEntry _fresh(Object? data) => CacheEntry(
  data: data,
  expiryDate: DateTime.now().add(const Duration(hours: 1)),
);

CacheEntry _expired(Object? data) => CacheEntry(
  data: data,
  expiryDate: DateTime.now().subtract(const Duration(seconds: 1)),
);

class _Repo with CacheMixin {
  _Repo(this.cacheService);

  @override
  final CacheService cacheService;

  int fetches = 0;
  bool fail = false;

  Future<int> value({bool forceRefresh = false, bool useOldOnError = false}) =>
      resolve<int>(
        key: 'k',
        fetcher: () async {
          fetches++;
          if (fail) throw StateError('fetch failed');
          return 3;
        },
        ttl: const Duration(minutes: 5),
        forceRefresh: forceRefresh,
        onErrorReturnOldCache: useOldOnError,
      );
}

class _DefaultRepo with CacheMixin {}

void main() {
  group('CacheEntry', () {
    test('isExpired depends on expiryDate', () {
      expect(_expired(1).isExpired, isTrue);
      expect(_fresh(1).isExpired, isFalse);
    });

    test('survives a JSON round trip', () {
      final entry = CacheEntry(data: {'a': 1}, expiryDate: DateTime(2030));
      final copy = CacheEntry.fromJson(
        jsonDecode(jsonEncode(entry.toJson())) as Map<String, dynamic>,
      );
      expect(copy.data, {'a': 1});
      expect(copy.expiryDate, DateTime(2030));
    });
  });

  group('MemoryCacheService', () {
    final cache = MemoryCacheService();

    setUp(cache.clearAll);
    tearDown(cache.clearAll);

    test('is a singleton', () {
      expect(MemoryCacheService(), same(cache));
    });

    test('reads what was written and null for a missing key', () async {
      await cache.write('k', _fresh('hi'));
      expect((await cache.read('k'))?.data, 'hi');
      expect(await cache.read('missing'), isNull);
    });

    test('delete removes only that entry', () async {
      await cache.write('a', _fresh(1));
      await cache.write('b', _fresh(2));
      await cache.delete('a');
      expect(await cache.read('a'), isNull);
      expect((await cache.read('b'))?.data, 2);
    });

    test('clearAll removes everything', () async {
      await cache.write('a', _fresh(1));
      await cache.write('b', _fresh(2));
      await cache.clearAll();
      expect(await cache.read('a'), isNull);
      expect(await cache.read('b'), isNull);
    });

    test('still returns an expired entry', () async {
      await cache.write('k', _expired(1));
      expect((await cache.read('k'))?.isExpired, isTrue);
    });
  });

  group('CacheMixin', () {
    late TestCache cache;
    late _Repo repo;

    setUp(() {
      cache = TestCache();
      repo = _Repo(cache);
    });

    test('uses MemoryCacheService by default', () {
      expect(_DefaultRepo().cacheService, same(MemoryCacheService()));
    });

    test('returns a valid entry without fetching', () async {
      cache.entries['k'] = _fresh(99);
      expect(await repo.value(), 99);
      expect(repo.fetches, 0);
    });

    test('fetches and stores the result with the given ttl', () async {
      expect(await repo.value(), 3);
      final entry = cache.entries['k']!;
      expect(entry.data, 3);
      final left = entry.expiryDate.difference(DateTime.now());
      expect(left, greaterThan(const Duration(minutes: 4)));
      expect(left, lessThanOrEqualTo(const Duration(minutes: 5)));
    });

    test('refetches an expired entry', () async {
      cache.entries['k'] = _expired(99);
      expect(await repo.value(), 3);
    });

    test('forceRefresh skips a valid entry and replaces it', () async {
      cache.entries['k'] = _fresh(99);
      expect(await repo.value(forceRefresh: true), 3);
      expect(cache.entries['k']!.data, 3);
    });

    test('onErrorReturnOldCache falls back to an expired entry', () async {
      cache.entries['k'] = _expired(50);
      repo.fail = true;
      expect(await repo.value(useOldOnError: true), 50);
    });

    test('rethrows without onErrorReturnOldCache or an entry', () async {
      repo.fail = true;
      await expectLater(repo.value(useOldOnError: true), throwsStateError);
      cache.entries['k'] = _expired(50);
      await expectLater(repo.value(), throwsStateError);
    });
  });
}
