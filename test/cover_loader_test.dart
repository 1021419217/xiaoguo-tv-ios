import 'dart:async';

import 'package:duanju_app/cover_loader.dart';
import 'package:duanju_app/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

class _CoverRepository extends FakeRepository {
  final started = <String>[];
  final pending = <String, Completer<String>>{};

  @override
  Future<String> cover(Drama drama, {bool force = false}) {
    started.add(drama.id);
    return (pending[drama.id] = Completer<String>()).future;
  }
}

String _id(int index) => 'hongguo:$index';

void main() {
  testWidgets('covers wait briefly, run twelve at a time, newest first', (
    tester,
  ) async {
    final repository = _CoverRepository();
    CoverRequest request(int index) =>
        CoverLoader.request(repository, drama('$index'));
    // 防抖 60ms，并发上限 12；取消的请求不进入队列，空出槽位时最新请求优先。
    final requests = {
      for (var index = 0; index < 14; index++) index: request(index),
    };

    await tester.pump(const Duration(milliseconds: 50));
    expect(repository.started, isEmpty);
    requests[13]!.cancel();
    await tester.pump(const Duration(milliseconds: 10));
    expect(repository.started, [
      for (var index = 0; index < 12; index++) _id(index),
    ]);

    requests[14] = request(14);
    requests[15] = request(15);
    await tester.pump(const Duration(milliseconds: 160));
    expect(repository.started, hasLength(12));

    repository.pending[_id(0)]!.complete('/covers/0.jpg');
    expect(await requests[0]!.file, '/covers/0.jpg');
    await tester.pump();
    expect(repository.started.last, _id(15));

    requests[14]!.cancel();
    repository.pending[_id(1)]!.completeError(StateError('失败'));
    await expectLater(requests[1]!.file, throwsStateError);
    await tester.pump();
    expect(repository.started.last, _id(12));

    repository.pending[_id(2)]!.complete('/covers/2.jpg');
    await tester.pump();
    expect(repository.started, hasLength(14));
    expect(repository.started, isNot(contains(_id(13))));
    expect(repository.started, isNot(contains(_id(14))));

    for (final completer in repository.pending.values) {
      if (!completer.isCompleted) completer.complete('');
    }
    await tester.pump();
  });
}
