/// Calendar maths. Every day is a UTC midnight, so clock changes can never
/// shift a date or make a day 23 or 25 hours long.
library;

const plannerYear = 2027;

/// The planner covers whole weeks around 2027 for both Monday and Sunday starts.
final firstDay = DateTime.utc(2026, 12, 27);
final lastDay = DateTime.utc(2028, 1, 2);
final dayCount = daysBetween(firstDay, lastDay) + 1;

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];
const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday', //
];

String shortMonth(int month) => monthNames[month - 1].substring(0, 3);
String shortWeekday(int weekday) => weekdayNames[weekday - 1].substring(0, 3);

DateTime dayOf(DateTime t) => DateTime.utc(t.year, t.month, t.day);
DateTime today() => dayOf(DateTime.now());
DateTime addDays(DateTime d, int n) => DateTime.utc(d.year, d.month, d.day + n);
int daysBetween(DateTime a, DateTime b) => b.difference(a).inDays;
int daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

DateTime clampDay(DateTime d) => d.isBefore(firstDay)
    ? firstDay
    : d.isAfter(lastDay)
    ? lastDay
    : d;

bool inPlanner(DateTime d) => !d.isBefore(firstDay) && !d.isAfter(lastDay);

String keyOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Parses `YYYY-MM-DD`, rejecting dates that don't exist such as 2027-02-29.
DateTime parseKey(String key) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
  if (m == null) throw FormatException('Not a date', key);
  final d = DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  if (keyOf(d) != key) throw FormatException('No such date', key);
  return d;
}

DateTime weekStart(DateTime d, {bool sunday = false}) =>
    addDays(d, -(sunday ? d.weekday % 7 : d.weekday - 1));

List<DateTime> weekOf(DateTime d, {bool sunday = false}) {
  final start = weekStart(d, sunday: sunday);
  return [for (var i = 0; i < 7; i++) addDays(start, i)];
}

/// The first day of every week that touches 2027.
List<DateTime> plannerWeeks({bool sunday = false}) {
  final end = DateTime.utc(plannerYear, 12, 31);
  return [
    for (
      var d = weekStart(DateTime.utc(plannerYear), sunday: sunday);
      !d.isAfter(end);
      d = addDays(d, 7)
    )
      d,
  ];
}

/// Whole weeks covering a month of 2027, including the neighbouring days.
List<DateTime> monthGrid(int month, {bool sunday = false}) {
  final start = weekStart(DateTime.utc(plannerYear, month), sunday: sunday);
  final last = DateTime.utc(plannerYear, month + 1, 0);
  final weeks = daysBetween(start, last) ~/ 7 + 1;
  return [for (var i = 0; i < weeks * 7; i++) addDays(start, i)];
}

/// ISO 8601 week number.
int isoWeek(DateTime d) {
  final thursday = addDays(d, 4 - d.weekday);
  return daysBetween(DateTime.utc(thursday.year), thursday) ~/ 7 + 1;
}

String longDate(DateTime d) =>
    '${weekdayNames[d.weekday - 1]}, ${d.day} ${shortMonth(d.month)}';

String weekTitle(DateTime start) {
  final end = addDays(start, 6);
  return start.month == end.month
      ? '${start.day} – ${end.day} ${shortMonth(end.month)}'
      : '${start.day} ${shortMonth(start.month)} – ${end.day} ${shortMonth(end.month)}';
}

/// Formats minutes since midnight.
String clock(int minutes, {bool h24 = false}) {
  final h = minutes ~/ 60 % 24, m = (minutes % 60).toString().padLeft(2, '0');
  if (h24) return '${h.toString().padLeft(2, '0')}:$m';
  return '${h % 12 == 0 ? 12 : h % 12}:$m ${h < 12 ? 'AM' : 'PM'}';
}
