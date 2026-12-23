import 'package:flutter/widgets.dart';

/// One load as a screen shows it. The last good [data] survives a refresh
/// and a failed refresh, so pages never blank out to a spinner again.
@immutable
class LoadState<T> {
  const LoadState({this.data, this.error, this.loading = false});
  final T? data;
  final Object? error;
  final bool loading;
  bool get hasData => data != null;

  /// Nothing to show yet: first load still running.
  bool get waiting => loading && data == null && error == null;
}

/// Runs a load and keeps its [LoadState]. Replaces the hand-written
/// `generation` counter and `mounted` checks: only the newest [reload]
/// may report, and nothing reports after [dispose].
class AsyncLoader<T> extends ValueNotifier<LoadState<T>> {
  AsyncLoader(this._load, {bool start = true})
    : super(LoadState<T>(loading: start)) {
    if (start) reload();
  }
  final Future<T> Function() _load;
  int _generation = 0;
  bool _disposed = false;

  /// Loads again; the returned future completes when this load settles and
  /// never throws (the error is in [value]).
  Future<void> reload() async {
    final generation = ++_generation;
    value = LoadState<T>(data: value.data, loading: true);
    try {
      final data = await _load();
      if (_disposed || generation != _generation) return;
      value = LoadState<T>(data: data);
    } catch (error) {
      if (_disposed || generation != _generation) return;
      value = LoadState<T>(data: value.data, error: error);
    }
  }

  /// Shows [data] (a saved copy) without ending a load in progress.
  void show(T data) {
    if (!_disposed) value = LoadState<T>(data: data, loading: value.loading);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Builds the three faces of an [AsyncLoader]: [loading] before any data,
/// [error] when the first load failed, [builder] once there is data (with
/// the state, to show a refresh in progress or a stale-data notice).
class NiuAsyncBuilder<T> extends StatelessWidget {
  const NiuAsyncBuilder({
    super.key,
    required this.loader,
    required this.loading,
    required this.error,
    required this.builder,
  });
  final AsyncLoader<T> loader;
  final WidgetBuilder loading;
  final Widget Function(BuildContext context, Object error) error;
  final Widget Function(BuildContext context, T data, LoadState<T> state)
  builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<LoadState<T>>(
    valueListenable: loader,
    builder: (context, state, _) {
      final data = state.data;
      if (data != null) return builder(context, data, state);
      final failure = state.error;
      if (failure != null && !state.loading) return error(context, failure);
      return loading(context);
    },
  );
}
