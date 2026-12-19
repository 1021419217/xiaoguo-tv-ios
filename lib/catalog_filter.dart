import 'models.dart';

enum CatalogSort {
  original('默认'),
  newest('最新'),
  hottest('最热');

  const CatalogSort(this.label);
  final String label;
}

enum DateWindow {
  all('全部', 0),
  week('1周内', 7),
  month('1个月内', 30),
  quarter('3个月内', 90),
  year('1年内', 365);

  const DateWindow(this.label, this.days);
  final String label;
  final int days;
  Duration get maxAge => Duration(days: days);
}

enum DurationWindow {
  all('全部', 0, 0),
  short('≤10分', 0, 600),
  medium('10–30分', 601, 1800),
  long('30–60分', 1801, 3600),
  xlong('>60分', 3601, 1 << 40);

  const DurationWindow(this.label, this.min, this.max);
  final String label;
  final int min;
  final int max;
  bool contains(int seconds) => seconds >= min && seconds <= max;
}

enum ViewsWindow {
  all('全部', 0),
  thousand('>1000', 1000),
  tenThousand('>1万', 10000),
  hundredThousand('>10万', 100000);

  const ViewsWindow(this.label, this.min);
  final String label;
  final double min;
}

class CatalogFilter {
  const CatalogFilter({
    this.sort = CatalogSort.original,
    this.date = DateWindow.all,
    this.duration = DurationWindow.all,
    this.views = ViewsWindow.all,
  });

  final CatalogSort sort;
  final DateWindow date;
  final DurationWindow duration;
  final ViewsWindow views;

  static const none = CatalogFilter();

  bool get isActive =>
      sort != CatalogSort.original ||
      date != DateWindow.all ||
      duration != DurationWindow.all ||
      views != ViewsWindow.all;

  CatalogFilter copyWith({
    CatalogSort? sort,
    DateWindow? date,
    DurationWindow? duration,
    ViewsWindow? views,
  }) => CatalogFilter(
    sort: sort ?? this.sort,
    date: date ?? this.date,
    duration: duration ?? this.duration,
    views: views ?? this.views,
  );

  bool matches(Drama drama) {
    if (date != DateWindow.all) {
      final when = parseDate(drama.onlineDate) ?? parseDate(drama.releaseDate);
      if (when == null) return false;
      if (DateTime.now().difference(when) > date.maxAge) return false;
    }
    if (duration != DurationWindow.all) {
      final seconds = parseDurationSeconds(drama.durationText);
      if (seconds == null || !duration.contains(seconds)) return false;
    }
    if (views != ViewsWindow.all) {
      final value = parseMetric(drama.views);
      if (value == null || value < views.min) return false;
    }
    return true;
  }

  List<Drama> apply(List<Drama> source) {
    if (!isActive) return source;
    final filtered = <Drama>[
      for (final drama in source)
        if (matches(drama)) drama,
    ];
    if (sort == CatalogSort.original || filtered.length < 2) return filtered;
    final indexed = <(int, Drama)>[
      for (var i = 0; i < filtered.length; i++) (i, filtered[i]),
    ];
    indexed.sort((a, b) {
      final left = a.$2;
      final right = b.$2;
      final compared = sort == CatalogSort.newest
          ? _dateEpoch(right).compareTo(_dateEpoch(left))
          : _hotValue(right).compareTo(_hotValue(left));
      return compared != 0 ? compared : a.$1.compareTo(b.$1);
    });
    return <Drama>[for (final entry in indexed) entry.$2];
  }

  int countFor(List<Drama> source) {
    if (!isActive) return source.length;
    var count = 0;
    for (final drama in source) {
      if (matches(drama)) count++;
    }
    return count;
  }

  List<({String label, CatalogFilter next})> get activeChips {
    final chips = <({String label, CatalogFilter next})>[];
    if (sort != CatalogSort.original) {
      chips.add((label: sort.label, next: copyWith(sort: CatalogSort.original)));
    }
    if (date != DateWindow.all) {
      chips.add((label: date.label, next: copyWith(date: DateWindow.all)));
    }
    if (duration != DurationWindow.all) {
      chips.add((
        label: duration.label,
        next: copyWith(duration: DurationWindow.all),
      ));
    }
    if (views != ViewsWindow.all) {
      chips.add((label: views.label, next: copyWith(views: ViewsWindow.all)));
    }
    return chips;
  }

  static int _dateEpoch(Drama drama) {
    final parsed = parseDate(drama.onlineDate) ?? parseDate(drama.releaseDate);
    return parsed?.millisecondsSinceEpoch ?? 0;
  }

  static double _hotValue(Drama drama) {
    final views = parseMetric(drama.views);
    if (views != null) return views;
    final heat = parseMetric(drama.heat);
    if (heat != null) return heat;
    return parseMetric(drama.score) ?? 0;
  }
}

double? parseMetric(String raw) {
  final text = raw.replaceAll(',', '').replaceAll(' ', '').trim();
  if (text.isEmpty) return null;
  final match = RegExp(
    r'([0-9]+(?:\.[0-9]+)?)\s*(亿|万|w|k|千|m)?',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  var value = double.tryParse(match.group(1)!);
  if (value == null) return null;
  switch ((match.group(2) ?? '').toLowerCase()) {
    case '亿':
      value *= 100000000;
    case '万':
    case 'w':
      value *= 10000;
    case 'k':
    case '千':
      value *= 1000;
    case 'm':
      value *= 1000000;
  }
  return value;
}

int? parseDurationSeconds(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final clock = RegExp(r'(\d{1,3}):(\d{2})(?::(\d{2}))?').firstMatch(text);
  if (clock != null) {
    final a = int.parse(clock.group(1)!);
    final b = int.parse(clock.group(2)!);
    final c = clock.group(3);
    return c != null ? a * 3600 + b * 60 + int.parse(c) : a * 60 + b;
  }
  var seconds = 0;
  final hours = RegExp(r'(\d+)\s*(?:小时|小時|h)').firstMatch(text);
  if (hours != null) seconds += int.parse(hours.group(1)!) * 3600;
  final minutes = RegExp(r'(\d+)\s*(?:分钟|分鐘|分|min)').firstMatch(text);
  if (minutes != null) seconds += int.parse(minutes.group(1)!) * 60;
  if (seconds > 0) return seconds;
  final secs = RegExp(r'(\d+)\s*(?:秒|sec|s)').firstMatch(text);
  if (secs != null) return int.parse(secs.group(1)!);
  return null;
}

DateTime? parseDate(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final match = RegExp(r'(20\d{2})[-/.年](\d{1,2})[-/.月](\d{1,2})').firstMatch(text);
  if (match != null) {
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
      return DateTime(year, month, day);
    }
  }
  return DateTime.tryParse(text);
}
