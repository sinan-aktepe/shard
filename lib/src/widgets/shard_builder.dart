import 'package:flutter/material.dart';
import '../state_management/shard.dart';
import 'shard_provider.dart';

/// A widget that rebuilds when the state of a [Shard] changes.
///
/// [ShardBuilder] listens to a shard and calls [builder] whenever the
/// state changes. It provides fine-grained control over when to rebuild
/// and when to trigger side effects.
///
/// ## Basic Usage
///
/// ```dart
/// ShardBuilder<CounterShard, int>(
///   builder: (context, count) {
///     return Text('Count: $count');
///   },
/// )
/// ```
///
/// ## With Listener
///
/// Use [listener] to perform side effects (like navigation or showing
/// snackbars) when state changes:
///
/// ```dart
/// ShardBuilder<AuthShard, AuthState>(
///   listener: (prev, curr) {
///     if (curr.isLoggedIn && !prev.isLoggedIn) {
///       Navigator.pushReplacementNamed(context, '/home');
///     }
///   },
///   builder: (context, state) {
///     return LoginForm(isLoading: state.isLoading);
///   },
/// )
/// ```
///
/// ## Conditional Rebuilding
///
/// Use [buildWhen] to control when the widget should rebuild:
///
/// ```dart
/// ShardBuilder<UserShard, UserState>(
///   buildWhen: (prev, curr) => prev.name != curr.name,
///   builder: (context, state) {
///     return Text('Hello, ${state.name}');
///   },
/// )
/// ```
///
/// ## Conditional Listening
///
/// Use [listenWhen] to control when the listener should be called:
///
/// ```dart
/// ShardBuilder<FormShard, FormState>(
///   listenWhen: (prev, curr) => curr.hasError && !prev.hasError,
///   listener: (prev, curr) {
///     ScaffoldMessenger.of(context).showSnackBar(
///       SnackBar(content: Text(curr.errorMessage)),
///     );
///   },
///   builder: (context, state) => MyForm(state: state),
/// )
/// ```
///
/// ## Direct Shard Reference
///
/// Optionally provide a [shard] directly instead of using context:
///
/// ```dart
/// final myShard = CounterShard();
///
/// ShardBuilder<CounterShard, int>(
///   shard: myShard,
///   builder: (context, count) => Text('Count: $count'),
/// )
/// ```
///
/// See also:
/// - [ShardSelector] for selecting specific parts of state
/// - [ShardProvider] for providing shards to the widget tree
class ShardBuilder<T extends Shard<S>, S> extends StatefulWidget {
  /// Builds the widget tree based on the current state.
  ///
  /// This function is called whenever the state changes (subject to
  /// [buildWhen]) and should return a widget.
  final Widget Function(BuildContext context, S state) builder;

  /// Optional direct reference to a shard instance.
  ///
  /// If not provided, the shard will be obtained from [ShardProvider]
  /// in the widget tree.
  final T? shard;

  /// Optional callback for side effects when state changes.
  ///
  /// Unlike [builder], this is not called on the initial build.
  /// Use this for navigation, showing dialogs, etc.
  final void Function(S prev, S curr)? listener;

  /// Optional condition for when to call [listener].
  ///
  /// If provided and returns `false`, [listener] will not be called.
  /// If not provided, [listener] is called on every state change.
  final bool Function(S previous, S current)? listenWhen;

  /// Optional condition for when to rebuild the widget.
  ///
  /// If provided and returns `false`, the widget will not rebuild.
  /// If not provided, the widget rebuilds on every state change.
  final bool Function(S previous, S current)? buildWhen;

  /// Creates a [ShardBuilder].
  ///
  /// The [builder] parameter is required and defines how to build
  /// the widget tree based on the current state.
  const ShardBuilder({
    super.key,
    required this.builder,
    this.shard,
    this.listener,
    this.listenWhen,
    this.buildWhen,
  });

  @override
  State<ShardBuilder<T, S>> createState() => _ShardBuilderState<T, S>();
}

class _ShardBuilderState<T extends Shard<S>, S>
    extends State<ShardBuilder<T, S>> {
  T? _shard;
  S? _previousState;

  void _initializeShard(T shard) {
    _shard = shard;
    _previousState = shard.state;
    _shard!.addListener(_onStateChanged);
  }

  @override
  void initState() {
    super.initState();
    // If shard is provided directly, we can use it immediately
    if (widget.shard != null) {
      _initializeShard(widget.shard!);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // When the shard comes from context, bind on first build and rebind if
    // the provider above starts supplying a different instance.
    if (widget.shard != null) return;
    final provided = ShardProvider.of<T>(context);
    if (!identical(provided, _shard)) {
      _shard?.removeListener(_onStateChanged);
      _initializeShard(provided);
    }
  }

  @override
  void didUpdateWidget(covariant ShardBuilder<T, S> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Rebind when a different shard instance is supplied via the [shard] prop.
    if (!identical(widget.shard, oldWidget.shard)) {
      _shard?.removeListener(_onStateChanged);
      _shard = null;
      _initializeShard(widget.shard ?? ShardProvider.of<T>(context));
    }
  }

  @override
  void dispose() {
    _shard?.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    if (_shard == null || !mounted) return;

    // _previousState is always assigned in _initializeShard before the
    // listener is attached, so the cast is safe even when S is nullable
    // (a null previous state is a legitimate value, not "uninitialized").
    final S previousState = _previousState as S;
    final S newState = _shard!.state;
    // Updated before the callbacks run: a listener may emit, which re-enters
    // this method and must see the current state as its previous one.
    _previousState = newState;

    final shouldListen =
        widget.listenWhen == null ||
        widget.listenWhen!(previousState, newState);

    if (widget.listener != null && shouldListen) {
      widget.listener!(previousState, newState);
    }

    final shouldBuild =
        widget.buildWhen == null || widget.buildWhen!(previousState, newState);

    // Rebuild only if shouldBuild is true
    if (shouldBuild && mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_shard == null) {
      // Return empty container while initializing
      return const SizedBox.shrink();
    }

    // Extract state from Shard
    final S state = _shard!.state;

    return widget.builder(context, state);
  }
}
