import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/shared/async_loader.dart';

void main() {
  test('keeps the last data through a failed refresh', () async {
    var fail = false;
    final loader = AsyncLoader<int>(() async {
      if (fail) throw StateError('offline');
      return 1;
    });
    await Future<void>.delayed(Duration.zero);
    expect(loader.value.data, 1);
    fail = true;
    await loader.reload();
    expect(loader.value.data, 1);
    expect(loader.value.error, isA<StateError>());
    loader.dispose();
  });

  test('only the newest load reports', () async {
    final first = Completer<int>();
    final second = Completer<int>();
    final queue = [first, second];
    final loader = AsyncLoader<int>(() => queue.removeAt(0).future);
    final reload = loader.reload();
    second.complete(2);
    await reload;
    first.complete(1);
    await Future<void>.delayed(Duration.zero);
    expect(loader.value.data, 2);
    loader.dispose();
  });

  test('nothing reports after dispose', () async {
    final done = Completer<int>();
    AsyncLoader<int>(() => done.future).dispose();
    done.complete(1);
    await Future<void>.delayed(Duration.zero);
  });
}
