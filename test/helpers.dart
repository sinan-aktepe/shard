import 'dart:async';

import 'package:shard/shard.dart';

/// In-memory storage whose loads can be held open or made to fail.
class TestStorage implements StateStorage {
  TestStorage([this.value]);

  String? value;
  int saves = 0;
  Object? loadError;
  Completer<void>? loadGate;

  @override
  Future<void> save(String key, String value) async {
    saves++;
    this.value = value;
  }

  @override
  Future<String?> load(String key) async {
    final stored = value;
    await loadGate?.future;
    if (loadError != null) throw loadError!;
    return stored;
  }
}

/// In-memory cache whose reads can fail and whose deletes can be held open.
class TestCache implements CacheService {
  final Map<String, CacheEntry> entries = {};
  Object? readError;
  Completer<void>? deleteGate;

  @override
  Future<void> write(String key, CacheEntry entry) async =>
      entries[key] = entry;

  @override
  Future<CacheEntry?> read(String key) async {
    if (readError != null) throw readError!;
    return entries[key];
  }

  @override
  Future<void> delete(String key) async {
    await deleteGate?.future;
    entries.remove(key);
  }

  @override
  Future<void> clearAll() async => entries.clear();
}

class Counter extends Shard<int> {
  Counter([super.initialState = 0]);

  void set(int value) => emit(value);
}
