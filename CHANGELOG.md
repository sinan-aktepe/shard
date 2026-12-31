## 1.0.3

No API was added or removed.

**Behavior changes to check when upgrading**

* `AsyncShardBuilder` draws its own default spinner and error text instead of using Material. If you omit `onLoading` or `onError`, they look slightly different, and tests that look for a `CircularProgressIndicator` no longer find one. Pass your own `onLoading` or `onError` to choose the look.
* `pubspec.yaml` now names the Flutter version that shard already needed: 3.38.4, the first one with Dart 3.10.3.

**Other**

* shard no longer imports `package:flutter/material.dart`, which Flutter has deprecated.
* New README, in which every example compiles as printed. The old `ShardObserver` and persistence examples did not.
* New example: a todo app whose list survives a restart.
* Fixed API docs: a dead link, broken references, and examples for `stateSerializer`, `AsyncError` and `enablePersistence` that did not compile.

## 1.0.2

Bug fixes only; no API was added or removed.

**Behavior changes to check when upgrading**

* `FutureShard` now caches only if you override `cacheKey`. The default key was the class name, so `UserShard('A')` and `UserShard('B')` served each other's data. To keep caching, add e.g. `String get cacheKey => 'user_$userId';`.
* `SimplePersistentShard` keeps a state change made before loading finished; it used to be replaced by the older stored value. If such changes build on the stored value (counters, appending to a list), override `onLoadComplete` to merge them.

**Persistence**

* Disposing a shard now saves a change that was still waiting for the auto-save debounce. It used to be lost.
* Auto-save no longer writes before the first load has finished, or when the persisted data did not change, so a failed load cannot lead to stored data being overwritten by an untouched state.
* `PersistentShard.retry()` completes only after loading has finished, and also loads when `autoLoad` is `false`.

**Async and caching**

* `FutureShard.refresh()` during the initial fetch no longer starts a second `build()`.
* `FutureShard.refresh()` can no longer lose the fresh cache entry to a slow cache delete.
* `StreamShard` reports an exception thrown by `build()` as `AsyncError` instead of crashing.
* `CacheMixin.resolve` rethrows the fetcher's error when reading the fallback from the cache also fails.

**Widgets**

* `ShardProvider.value`, and the `shard` parameter of `ShardBuilder` and `ShardSelector`, now follow a new instance passed on rebuild.
* `ShardBuilder` calls `listener`, `listenWhen` and `buildWhen` when the previous state is `null`, and passes the correct previous state after a `listener` emits.
* `ShardSelector` builds when the selected value is `null`, and uses a changed `selector` right away.

**Other**

* `debounce` does nothing on a disposed shard.
* `throttle` respects a changed `duration` once the active window ends.

## 1.0.1

* Updated README with improved documentation and examples
* Added missing feature examples: `StreamShard`, `MultiShardProvider`, `CacheMixin`, `ShardObserver`

## 1.0.0

* **Stable release** – Public API is now frozen for 1.x.
* No API changes from 1.0.0-dev.1.

## 1.0.0-dev.1

* **New**: [ShardLocator] for singleton registration
  * `registerSingleton<T>(T instance)` - Register an existing instance
  * `registerLazySingleton<T>(T Function() factory)` - Register a factory, instantiated on first [get]
  * `get<T>()` - Resolve the registered singleton
  * `isRegistered<T>()` - Check if a type is registered
  * `reset()` - Clear all registrations (e.g. in test setUp)
* **New**: `stateSerializer<T>()` factory function for JSON-based serialization
  * Eliminates the need to create separate serializer classes
  * Works with any object that has `toJson()` and `fromJson()` methods
  * Supports lists, maps, and nested objects
* **New**: [StringSerializer] for simple string state persistence

## 0.3.0

* **New**: Built-in caching support for [FutureShard]
* **New**: [CacheService] interface for cache storage backends
* **New**: [MemoryCacheService] singleton for in-memory caching
* **New**: [CacheEntry] class for cache entries with expiration
* **New**: [CacheMixin] for repository-level caching with `resolve` method

## 0.2.0

* **BREAKING CHANGE**: `PersistentShard<T>` is now `PersistentShard<T, K>`
  * `T` - Full state type
  * `K` - Persistence data type (can be a subset of T)
  * Allows persisting only the data you need, excluding loading states, errors, etc.
* **BREAKING CHANGE**: `StatePersistenceMixin<T>` is now `StatePersistenceMixin<T, K>`
* **BREAKING CHANGE**: Added `onLoadComplete(K? data)` callback
  * Called when load operation completes (replaces automatic state update)
  * Receives the loaded data as parameter
  * `null` is passed when storage is empty (first launch)
  * Developers have full control over how loaded data is merged into state
* **BREAKING CHANGE**: New abstract method `toPersistence(T state)` required
  * Extracts the data to persist from the current state
* **BREAKING CHANGE**: `StateSerializer<T>` is now `StateSerializer<K>` in persistence config
* **BREAKING CHANGE**: Removed `clear()` method from `StateStorage` interface
  * The `clear()` method was removed because it cleared all storage data, which is not useful for developers
  * Developers can reset state by using `emit(initialState)` - auto-save will automatically sync to storage
* **BREAKING CHANGE**: Removed `clearStorage()` method from `StatePersistenceMixin`
* **BREAKING CHANGE**: Removed `clear()` method from `PersistentShard`
  * Developers now have full control over state reset using `emit()` method
* **New**: `SimplePersistentShard<T>` class for simple cases
  * Use when state type and persistence type are the same
  * No need to override `toPersistence` or `onLoadComplete`
  * Reduces boilerplate for simple use cases

## 0.1.0

* Added **MultiShardProvider** widget. Simplifies providing multiple shards to the widget tree
* **Type-safety improvements**
  * Removed unsafe `dynamic` casts in widget layer
  * Improved generic type preservation throughout the widget tree
  * Better compile-time type checking
* **Development improvements**
  * Added `flutter_lints` as dev dependency for better code quality

## 0.0.2

* Updated package metadata and documentation links
* Added homepage URL pointing to documentation site
* Added issue tracker link
* Added documentation URL
* Added package topics for better discoverability
* Removed flutter_lints dependency from dev_dependencies

## 0.0.1

* Initial release of Shard - A powerful, lightweight state management solution for Flutter
* Core state management with [Shard] class
* Built-in persistence support with [PersistentShard]
* Async state management with [FutureShard] and [StreamShard]
* Debounce and throttle mixins
* Widget integration with [ShardProvider], [ShardBuilder], and [ShardSelector]
* Observer pattern for global state monitoring
