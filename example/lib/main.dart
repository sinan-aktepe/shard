import 'package:flutter/material.dart';
import 'package:shard/shard.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const TodoApp());

// ---------------------------------------------------------------- state

class Todo {
  const Todo({required this.id, required this.title, this.done = false});

  Todo.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      title = json['title'] as String,
      done = json['done'] as bool;

  final String id;
  final String title;
  final bool done;

  Todo toggled() => Todo(id: id, title: title, done: !done);

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'done': done};
}

class TodoState {
  const TodoState({this.todos = const [], this.isLoaded = false, this.error});

  final List<Todo> todos;
  final bool isLoaded;
  final String? error;
}

/// Holds the whole [TodoState], but stores only the list of todos.
class TodoShard extends PersistentShard<TodoState, List<Todo>> {
  TodoShard()
    : super(
        const TodoState(),
        storageFactory: SharedPreferencesStorage.create,
        serializer: stateSerializer<List<Todo>>(
          fromJson: (json) => [
            for (final item in json as List)
              Todo.fromJson(item as Map<String, dynamic>),
          ],
          toJson: (todos) => [for (final todo in todos) todo.toJson()],
        ),
        // Save every change at once, so that none is lost if the app is
        // killed. The default waits 500 ms, which suits rapid changes.
        debounceDuration: Duration.zero,
      );

  @override
  String get persistenceKey => 'todos';

  @override
  List<Todo> toPersistence(TodoState state) => state.todos;

  @override
  void onLoadComplete(List<Todo>? data) => _show(data ?? const []);

  @override
  void onLoadError(Object error, StackTrace? stackTrace) {
    super.onLoadError(error, stackTrace);
    emit(
      const TodoState(isLoaded: true, error: 'Saved todos could not be read.'),
    );
  }

  void add(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    _show([...state.todos, Todo(id: id, title: trimmed)]);
  }

  void toggle(String id) => _show([
    for (final todo in state.todos) todo.id == id ? todo.toggled() : todo,
  ]);

  void remove(String id) => _show([
    for (final todo in state.todos)
      if (todo.id != id) todo,
  ]);

  // Every change goes through emit, and shard saves it on its own.
  void _show(List<Todo> todos) => emit(TodoState(todos: todos, isLoaded: true));
}

/// Tells shard where to keep the data. Any key-value store works.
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

// ------------------------------------------------------------------- UI

class TodoApp extends StatelessWidget {
  const TodoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Shard Todos',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: ShardProvider<TodoShard>(
        create: TodoShard.new,
        child: const TodoScreen(),
      ),
    );
  }
}

class TodoScreen extends StatelessWidget {
  const TodoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Todos'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            // Rebuilds only when the number of open todos changes.
            child: ShardSelector<TodoShard, TodoState, int>(
              selector: (state) => state.todos.where((t) => !t.done).length,
              builder: (context, open) => Text('$open open'),
            ),
          ),
        ],
      ),
      body: ShardBuilder<TodoShard, TodoState>(
        builder: (context, state) => Column(
          children: [
            _NewTodo(enabled: state.isLoaded),
            if (state.error case final error?) Text(error),
            Expanded(
              child: ListView(
                children: [for (final todo in state.todos) _TodoTile(todo)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewTodo extends StatefulWidget {
  const _NewTodo({required this.enabled});

  final bool enabled;

  @override
  State<_NewTodo> createState() => _NewTodoState();
}

class _NewTodoState extends State<_NewTodo> {
  final _controller = TextEditingController();

  void _add() {
    context.read<TodoShard>().add(_controller.text);
    _controller.clear();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: TextField(
        controller: _controller,
        enabled: widget.enabled,
        onSubmitted: (_) => _add(),
        decoration: InputDecoration(
          hintText: 'What needs doing?',
          suffixIcon: IconButton(
            tooltip: 'Add',
            icon: const Icon(Icons.add),
            onPressed: widget.enabled ? _add : null,
          ),
        ),
      ),
    );
  }
}

class _TodoTile extends StatelessWidget {
  const _TodoTile(this.todo);

  final Todo todo;

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      value: todo.done,
      onChanged: (_) => context.read<TodoShard>().toggle(todo.id),
      title: Text(todo.title),
      secondary: IconButton(
        tooltip: 'Delete',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => context.read<TodoShard>().remove(todo.id),
      ),
    );
  }
}
