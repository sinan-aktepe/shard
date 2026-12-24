import 'package:flutter/material.dart';

import '../caching/cache_entry.dart';
import '../caching/cache_service.dart';
import '../caching/memory_cache_service.dart';
import 'async_value.dart';
import 'shard.dart';

/// A [Shard] that manages asynchronous state from a [Future].
///
/// [FutureShard] automatically executes [build] when initialized and
/// manages the loading, data, and error states through [AsyncValue].
///
/// ## Creating a FutureShard
///
/// ```dart
/// class UserShard extends FutureShard<User> {
///   final String userId;
///   final UserRepository repository;
///
///   UserShard({required this.userId, required this.repository});
///
///   @override
///   Future<User> build() async {
///     return await repository.getUser(userId);
///   }
/// }
/// ```
///
/// ## Usage in UI
///
/// ```dart
/// AsyncShardBuilder<UserShard, User>(
///   onLoading: (context) => CircularProgressIndicator(),
///   onData: (context, user) => Text('Hello, ${user.name}'),
///   onError: (context, error, stackTrace) => Text('Error: $error'),
/// )
/// ```
///
/// ## Refreshing Data
///
/// Call [refresh] to re-execute the [build] method:
///
/// ```dart
/// final userShard = context.read<UserShard>();
/// userShard.refresh();
/// ```
///
/// ## Caching
///
/// Override [cacheKey] to cache the result:
///
/// ```dart
/// class UserShard extends FutureShard<User> {
///   final String userId;
///
///   UserShard({required this.userId});
///
///   @override
///   String get cacheKey => 'user_$userId';
///
///   @override
///   Future<User> build() async => api.getUser(userId);
/// }
/// ```
///
/// To turn caching off conditionally, override [allowCache]:
///
/// ```dart
/// @override
/// bool get allowCache => false;
/// ```
///
/// The data is cached directly as-is, without any serialization. This works for any type
/// that can be stored in memory (or disk if using a persistent cache service).
///
/// See also:
/// - [StreamShard] for Stream-based async state management
/// - [AsyncValue] for the state representation
/// - [AsyncShardBuilder] for building UI based on async state
/// - [CacheService] for cache storage implementations
abstract class FutureShard<T> extends Shard<AsyncValue<T>> {
  bool _isRefreshing = false;
  bool _forceRefresh = false;

  /// Creates a [FutureShard] with an initial loading state.
  FutureShard() : super(AsyncLoading<T>());

  /// Whether caching is enabled for this shard.
  ///
  /// When `true`, a shard that overrides [cacheKey] caches fetched data using
  /// [cacheService].
  /// Override this getter to disable caching:
  ///
  /// ```dart
  /// @override
  /// bool get allowCache => false;
  /// ```
  ///
  /// Defaults to `true`.
  bool get allowCache => true;

  /// The cache service to use for storing cached data.
  ///
  /// Override this getter to provide a custom cache service.
  /// Defaults to [MemoryCacheService] singleton.
  ///
  /// ```dart
  /// @override
  /// CacheService get cacheService => MyCustomCacheService();
  /// ```
  CacheService get cacheService => MemoryCacheService();

  /// The cache key used to store and retrieve cached data.
  ///
  /// Nothing is cached until you override this getter, because the default
  /// (the runtime type name) cannot tell two instances of the same type apart.
  /// Include every input that distinguishes one instance from another:
  ///
  /// ```dart
  /// @override
  /// String get cacheKey => 'user_$userId';
  /// ```
  String get cacheKey {
    _defaultKeyRead = true;
    return runtimeType.toString();
  }

  bool _defaultKeyRead = false;

  /// The key to cache under, or `null` when this shard must not cache.
  ///
  /// Overrides may build on `super.cacheKey`; only a key that is still the
  /// plain default is rejected.
  String? get _effectiveCacheKey {
    if (!allowCache) return null;
    _defaultKeyRead = false;
    final key = cacheKey;
    return _defaultKeyRead && key == runtimeType.toString() ? null : key;
  }

  /// The time-to-live duration for cached data.
  ///
  /// Override this getter to customize cache expiration.
  /// Defaults to 1 hour.
  ///
  /// ```dart
  /// @override
  /// Duration get cacheTTL => Duration(hours: 2);
  /// ```
  Duration get cacheTTL => const Duration(hours: 1);

  /// Builds and returns the [Future] that produces the data.
  ///
  /// This method is called automatically when the shard is initialized
  /// and when [refresh] is called.
  ///
  /// Override this method to define how data should be fetched:
  ///
  /// ```dart
  /// @override
  /// Future<User> build() async {
  ///   return await api.fetchUser(userId);
  /// }
  /// ```
  @protected
  Future<T> build();

  /// Re-executes [build] to refresh the data.
  ///
  /// The state transitions to [AsyncLoading] (retaining previous data)
  /// before executing [build] again.
  ///
  /// If a refresh is already in progress, this method does nothing.
  ///
  /// When caching is enabled, this method invalidates the cache and
  /// fetches fresh data.
  ///
  /// ```dart
  /// void onRefreshPressed() {
  ///   myShard.refresh();
  /// }
  /// ```
  void refresh({bool invalidateCache = true}) {
    if (_isRefreshing || isDisposed) return;
    _isRefreshing = true;
    _forceRefresh = invalidateCache;

    emit(AsyncLoading<T>(previousData: state.dataOrNull));
    _fetch();
  }

  /// Called when the shard is initialized.
  ///
  /// Automatically starts fetching data by calling [build].
  @override
  @mustCallSuper
  void onInit() {
    super.onInit();
    // Marks the initial fetch as in progress, so a [refresh] triggered before
    // it completes does not start a second concurrent [build].
    _isRefreshing = true;
    _fetch();
  }

  Future<void> _fetch() async {
    final key = _effectiveCacheKey;

    // Awaited, so a slow delete cannot remove the fresh entry written below.
    if (key != null && _forceRefresh) {
      try {
        await cacheService.delete(key);
      } catch (e) {
        // Cache delete failed, continue to fetch fresh data
      }
      if (isDisposed) return;
    }

    // Try to load from cache if enabled and not forcing refresh
    if (key != null && !_forceRefresh) {
      try {
        final cachedEntry = await cacheService.read(key);
        if (cachedEntry != null && !cachedEntry.isExpired) {
          try {
            final cachedData = cachedEntry.data as T;
            if (isDisposed) return;
            emit(AsyncData<T>(cachedData));
            _isRefreshing = false;
            return;
          } catch (e) {
            // Type cast failed, continue to fetch fresh data
          }
        }
      } catch (e) {
        // Cache read failed, continue to fetch fresh data
      }
    }

    // Fetch fresh data
    try {
      final result = await build();
      if (isDisposed) return;

      // Save to cache if enabled
      if (key != null) {
        try {
          final entry = CacheEntry(
            data: result,
            expiryDate: DateTime.now().add(cacheTTL),
          );
          await cacheService.write(key, entry);
        } catch (e) {
          // Cache write failed, but don't fail the fetch
        }
      }

      emit(AsyncData<T>(result));
    } catch (e, st) {
      if (isDisposed) return;
      addError(e, st);
      emit(AsyncError<T>(e, st, state.dataOrNull));
    } finally {
      _isRefreshing = false;
      _forceRefresh = false;
    }
  }
}
