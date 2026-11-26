import 'package:doc_viewer_app/core/utils/relative_time_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 26, 15, 30);

  test('formatRelativeTime covers minutes, hours, days, and dates', () {
    expect(formatRelativeTime(now, now: now), 'Just now');
    expect(formatRelativeTime(now.add(const Duration(minutes: 5)), now: now),
        'Just now');
    expect(formatRelativeTime(DateTime(2026, 11, 26, 15, 10), now: now),
        '20 min ago');
    expect(formatRelativeTime(DateTime(2026, 11, 26, 9), now: now), '6 h ago');
    expect(formatRelativeTime(DateTime(2026, 11, 25, 23), now: now),
        'Yesterday');
    expect(formatRelativeTime(DateTime(2026, 11, 22), now: now), '4 days ago');
    expect(formatRelativeTime(DateTime(2026, 3, 4), now: now), 'Mar 4');
    expect(formatRelativeTime(DateTime(2025, 12, 31), now: now),
        'Dec 31, 2025');
  });

  test('HistoryPeriod buckets by calendar day', () {
    expect(HistoryPeriod.of(DateTime(2026, 11, 26, 0, 1), now: now),
        HistoryPeriod.today);
    expect(HistoryPeriod.of(DateTime(2026, 11, 25, 23, 59), now: now),
        HistoryPeriod.yesterday);
    expect(HistoryPeriod.of(DateTime(2026, 11, 21), now: now),
        HistoryPeriod.thisWeek);
    expect(HistoryPeriod.of(DateTime(2026, 11, 19), now: now),
        HistoryPeriod.earlier);
  });
}
