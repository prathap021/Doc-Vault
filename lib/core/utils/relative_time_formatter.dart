import '../constants/app_strings.dart';

/// Calendar-day distance between [time] and [now], immune to DST shifts.
int _calendarDaysBetween(DateTime time, DateTime now) {
  final day = DateTime.utc(time.year, time.month, time.day);
  final today = DateTime.utc(now.year, now.month, now.day);
  return today.difference(day).inDays;
}

/// Short, human-friendly label for when a document was last opened:
/// "Just now", "5 min ago", "3 h ago", "Yesterday", "4 days ago", "Mar 4",
/// or "Mar 4, 2025" for previous years.
String formatRelativeTime(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final elapsed = current.difference(time);
  if (elapsed.isNegative || elapsed.inMinutes < 1) return AppStrings.justNow;

  final days = _calendarDaysBetween(time, current);
  if (days == 0) {
    return elapsed.inMinutes < 60
        ? AppStrings.minutesAgo(elapsed.inMinutes)
        : AppStrings.hoursAgo(elapsed.inHours);
  }
  if (days == 1) return AppStrings.yesterday;
  if (days < 7) return AppStrings.daysAgo(days);

  final month = AppStrings.monthAbbreviations[time.month - 1];
  return time.year == current.year
      ? '$month ${time.day}'
      : '$month ${time.day}, ${time.year}';
}

enum HistoryPeriod {
  today(AppStrings.historyToday),
  yesterday(AppStrings.historyYesterday),
  thisWeek(AppStrings.historyThisWeek),
  earlier(AppStrings.historyEarlier);

  const HistoryPeriod(this.label);

  final String label;

  static HistoryPeriod of(DateTime time, {DateTime? now}) {
    final days = _calendarDaysBetween(time, now ?? DateTime.now());
    if (days <= 0) return HistoryPeriod.today;
    if (days == 1) return HistoryPeriod.yesterday;
    if (days < 7) return HistoryPeriod.thisWeek;
    return HistoryPeriod.earlier;
  }
}
