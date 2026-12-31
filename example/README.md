# Shard example

A small todo app: add, tick off and delete todos, then close the app and open it again. The list is
still there, because `TodoShard` is a `PersistentShard` that saves every change on its own. All the
code is in [lib/main.dart](lib/main.dart).

```bash
flutter run
```
