<p align="center">
  <img src="https://shard-68cbe.web.app/logo.png" alt="Shard" width="96" />
</p>

<h1 align="center">Shard</h1>

<p align="center">
  State management for Flutter with persistence built in.<br/>
  No code generation, no dependencies.
</p>

<p align="center">
  <a href="https://pub.dev/packages/shard"><img src="https://img.shields.io/pub/v/shard.svg" alt="pub version" /></a>
  <a href="https://github.com/sinan-aktepe/shard/actions/workflows/ci.yml"><img src="https://github.com/sinan-aktepe/shard/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
  <a href="https://github.com/sinan-aktepe/shard/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT license" /></a>
</p>

---

A shard is a class that holds one piece of state. Call `emit` with a new state, and the widgets that
use it rebuild. Change its base class, and the state survives an app restart.

- [Quick start](#quick-start)
- [Make it survive a restart](#make-it-survive-a-restart)
- [Load data](#load-data)
- [Also included](#also-included)
- [Full documentation](https://shard-68cbe.web.app/en/getting-started/introduction)

## Quick start

```bash
flutter pub add shard
```

Define a shard, provide it, and build from it:

```dart
import 'package:flutter/material.dart';
import 'package:shard/shard.dart';

class CounterShard extends Shard<int> {
  CounterShard() : super(0);

  void increment() => emit(state + 1);
}

void main() {
  runApp(
    ShardProvider<CounterShard>(
      create: () => CounterShard(),
      child: const MaterialApp(home: CounterScreen()),
    ),
  );
}

class CounterScreen extends StatelessWidget {
  const CounterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ShardBuilder<CounterShard, int>(
          builder: (context, count) => Text('Count: $count'),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.read<CounterShard>().increment(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
```

`ShardProvider` creates the shard and disposes it when it leaves the widget tree.

## Make it survive a restart

Shard has no dependencies, so you choose where the data is stored. This example uses
`shared_preferences`:

```bash
flutter pub add shared_preferences
```

Then stop the app and start it again. A hot restart does not load a new plugin.

Tell shard how to save and load a string, once per app. Then change the base class of `CounterShard`.
The widgets stay as they are:

```dart
import 'package:shard/shard.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SharedPreferencesStorage implements StateStorage {
  SharedPreferencesStorage(this._prefs);

  static Future<SharedPreferencesStorage> create() async =>
      SharedPreferencesStorage(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  @override
  Future<void> save(String key, String value) => _prefs.setString(key, value);

  @override
  Future<String?> load(String key) async => _prefs.getString(key);
}

class CounterShard extends SimplePersistentShard<int> {
  CounterShard()
    : super(
        0,
        storageFactory: SharedPreferencesStorage.create,
        serializer: const IntSerializer(),
      );

  @override
  String get persistenceKey => 'counter';

  void increment() => emit(state + 1);
}
```

To store your own class, build a serializer from its `toJson` and `fromJson`:

```dart
import 'package:shard/shard.dart';

class Settings {
  const Settings({this.darkMode = false});

  Settings.fromJson(Map<String, dynamic> json)
    : darkMode = json['darkMode'] as bool;

  final bool darkMode;

  Map<String, dynamic> toJson() => {'darkMode': darkMode};
}

final settingsSerializer = stateSerializer<Settings>(
  fromJson: (json) => Settings.fromJson(json as Map<String, dynamic>),
  toJson: (settings) => settings.toJson(),
);
```

Good to know:

- **When it saves:** half a second after the last change, and when the shard is disposed. If the app is
  killed before that, the last change is lost. Pass `debounceDuration: Duration.zero` to save at once.
- **When it fails:** the app keeps running. The error goes to `onLoadError` or `onSaveError`, which you
  can override, and to your `ShardObserver` if you set one.
- **While it loads:** if the state changes before loading has finished, the new state wins.

To save only part of the state, use `PersistentShard`, as the
[example app](https://github.com/sinan-aktepe/shard/blob/main/example/lib/main.dart) does. The
[Persistent Shard](https://shard-68cbe.web.app/en/all-shards/persistent-shard) page covers the rest.

## Load data

A `FutureShard` runs `build` when it is created and tracks loading, data and error for you:

```dart
import 'package:flutter/material.dart';
import 'package:shard/shard.dart';

class QuoteShard extends FutureShard<String> {
  @override
  Future<String> build() async {
    // Your API call goes here.
    await Future<void>.delayed(const Duration(seconds: 1));
    return 'Simplicity is prerequisite for reliability.';
  }
}

void main() {
  runApp(
    ShardProvider<QuoteShard>(
      create: () => QuoteShard(),
      child: const MaterialApp(home: QuoteScreen()),
    ),
  );
}

class QuoteScreen extends StatelessWidget {
  const QuoteScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: AsyncShardBuilder<QuoteShard, String>(
          onLoading: (context) => const CircularProgressIndicator(),
          onData: (context, quote) => Text(quote),
          onError: (context, error, stackTrace) => Text('Error: $error'),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.read<QuoteShard>().refresh(),
        child: const Icon(Icons.refresh),
      ),
    );
  }
}
```

During a refresh, the previous data stays on screen until the new data arrives. If the refresh fails,
`onError` is shown instead.

## Also included

| | |
|---|---|
| [StreamShard](https://shard-68cbe.web.app/en/all-shards/stream-shard) | The same loading, data and error states for a `Stream` |
| [ShardSelector](https://shard-68cbe.web.app/en/essentials/widgets#shardselector) | Rebuilds only when the part of the state you select changes |
| [MultiShardProvider](https://shard-68cbe.web.app/en/essentials/widgets#multishardprovider) | Provides several shards without nesting |
| [Debounce and throttle](https://shard-68cbe.web.app/en/essentials/core-concepts#additional-helpers) | Built into every shard, for search fields and infinite scroll |
| [ShardObserver](https://shard-68cbe.web.app/en/essentials/observing-a-shard) | One place to log every state change and error |
| [Response caching](https://shard-68cbe.web.app/en/essentials/response-caching) | Keeps fetched data for a set time, in a `FutureShard` or a repository |
| [ShardLocator](https://shard-68cbe.web.app/en/essentials/shard-locator) | A small service locator for API clients and repositories |

## Requirements

Dart 3.10.3 and Flutter 3.38.4, or newer.

Found a bug or missing something? Please [open an issue](https://github.com/sinan-aktepe/shard/issues).

## License

MIT, see [LICENSE](https://github.com/sinan-aktepe/shard/blob/main/LICENSE).
