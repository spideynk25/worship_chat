import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared Riverpod 3 [Notifier] helper replacing `StateProvider` cleanly
/// without relying on `package:flutter_riverpod/legacy.dart`.
class MutableStateNotifier<T> extends Notifier<T> {
  MutableStateNotifier(this._initialValueBuilder);

  final T Function() _initialValueBuilder;

  @override
  T build() => _initialValueBuilder();

  /// Whether the backing provider container/ref is still mounted.
  bool get mounted => ref.mounted;

  /// Current state value.
  T get current => state;

  /// Replaces the current state safely if mounted.
  void set(T value) {
    if (!ref.mounted) return;
    state = value;
  }

  /// Transforms and updates state safely if mounted.
  void update(T Function(T current) transform) {
    if (!ref.mounted) return;
    state = transform(state);
  }
}
