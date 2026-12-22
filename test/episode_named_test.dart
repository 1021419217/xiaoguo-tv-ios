import 'package:duanju_app/models.dart';
import 'package:flutter_test/flutter_test.dart';

Episode episode(int number, String title) => Episode({
  'id': 'ep-$number',
  'title': title,
  'currentEpisode': number,
}, number);

void main() {
  test('文件名式分集标题不触发命名分集单列', () {
    final episodes = [
      episode(1, '第1集'),
      episode(2, '网调离异的母亲3_720P_AI_logo_bilingual'),
      episode(3, '网调离异的母亲2_720P_AI_logo_bilingual'),
      episode(4, '剧名4.mp4'),
      episode(5, '第5集'),
    ];
    expect(episodes.map((e) => e.named), everyElement(isFalse));
    expect(episodesNamed(episodes), isFalse);
    expect(episodes[1].label, '第 2 集');
    expect(episodes[3].label, '第 4 集');
  });

  test('真正的命名分集仍按标题单列显示', () {
    final episodes = [
      episode(1, '正片'),
      episode(2, '花絮'),
      episode(3, '预告'),
    ];
    expect(episodes.map((e) => e.named), everyElement(isTrue));
    expect(episodesNamed(episodes), isTrue);
  });
}
