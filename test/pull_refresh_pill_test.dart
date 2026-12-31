import 'dart:async';

import 'package:duanju_app/ui/widgets/pull_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('PullRefresh 刷新中显示 270° 开口细弧而非圆环或胶囊',
      (tester) async {
    final key = GlobalKey<PullRefreshState>();
    final done = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PullRefresh(
            key: key,
            onRefresh: () => done.future,
            child: const Center(child: Text('content')),
          ),
        ),
      ),
    );

    expect(find.text('content'), findsOneWidget);
    key.currentState!.show();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 28x28 开口细弧（270° + 中心点），不再是 62x28 胶囊或大圆环。
    final arc = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.size == const Size.square(28),
    );
    expect(arc, findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.maxWidth == 62 &&
            w.constraints?.maxHeight == 28,
      ),
      findsNothing,
    );

    done.complete();
    await tester.pump(const Duration(milliseconds: 900));
  });
}
