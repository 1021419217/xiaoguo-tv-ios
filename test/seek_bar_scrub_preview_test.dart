import 'package:duanju_app/ui/widgets/seek_bar.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpFrames(WidgetTester tester, int frames) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('SeekBar 拖动时弹出 ScrubPreview 时间卡', (tester) async {
    var value = 5000.0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: StatefulBuilder(
            builder: (context, setState) => Center(
              child: SizedBox(
                width: 300,
                child: SeekBar(
                  value: value,
                  duration: 100000,
                  buffered: 0,
                  showTimes: false,
                  onStart: (v) => setState(() {}),
                  onChanged: (v) => setState(() => value = v),
                  onEnd: (v) => setState(() {}),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('00:05'), findsNothing);

    final center = tester.getCenter(find.byType(SeekBar));
    final gesture = await tester.startGesture(center);
    await pumpFrames(tester, 4);
    // 初始目标 = 基准位置 00:05
    expect(find.text('00:05'), findsOneWidget);

    await gesture.moveBy(const Offset(40, 0));
    await pumpFrames(tester, 12);
    // 40 / 286 * 100000 ≈ 13986ms → 5000 + 13986 = 18986 → 00:18
    expect(find.text('00:18'), findsOneWidget);

    await gesture.up();
    await pumpFrames(tester, 40);
    // 松手后预览淡出移除
    expect(find.text('00:18'), findsNothing);
  });

  testWidgets('SeekBar 悬停（鼠标）显示预览，离开后收起', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: SizedBox(
              width: 300,
              child: SeekBar(
                value: 5000,
                duration: 100000,
                buffered: 0,
                showTimes: false,
              ),
            ),
          ),
        ),
      ),
    );
    final center = tester.getCenter(find.byType(SeekBar));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: center);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(center);
    await pumpFrames(tester, 20);
    // 悬停在正中 → 约 50000ms → 00:50
    expect(find.text('00:50'), findsOneWidget);

    await mouse.moveTo(center + const Offset(0, 200));
    await pumpFrames(tester, 40);
    expect(find.text('00:50'), findsNothing);
  });
}
