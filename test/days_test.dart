import 'package:flutter_test/flutter_test.dart';
import 'package:planner2027/core/days.dart';

DateTime d(int m, int day, [int y = 2027]) => DateTime.utc(y, m, day);

void main() {
  test('2027 has the right shape', () {
    // First weekday of each month, from a printed 2027 calendar.
    const first = [5, 1, 1, 4, 6, 2, 4, 7, 3, 5, 1, 3];
    const length = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    for (var m = 1; m <= 12; m++) {
      expect(d(m, 1).weekday, first[m - 1], reason: monthNames[m - 1]);
      expect(daysInMonth(2027, m), length[m - 1]);
    }
    expect(length.reduce((a, b) => a + b), 365);
    expect(weekdayNames[d(12, 25).weekday - 1], 'Saturday');
    expect(longDate(d(1, 1)), 'Friday, 1 Jan');
  });

  for (final sunday in [false, true]) {
    test('month grids are whole weeks, sunday=$sunday', () {
      for (var m = 1; m <= 12; m++) {
        final grid = monthGrid(m, sunday: sunday);
        expect(grid.length % 7, 0);
        expect(grid.first.weekday, sunday ? 7 : 1);
        expect(
          grid.where((x) => x.year == 2027 && x.month == m).length,
          daysInMonth(2027, m),
        );
        expect(grid.every(inPlanner), isTrue);
        for (var i = 1; i < grid.length; i++) {
          expect(daysBetween(grid[i - 1], grid[i]), 1);
        }
        // No week that is entirely another month.
        expect(grid[6].month == m, isTrue);
        expect(grid[grid.length - 7].month == m, isTrue);
      }
    });

    test('weeks cover every day of 2027 once, sunday=$sunday', () {
      final weeks = plannerWeeks(sunday: sunday);
      expect(weeks.length, 53);
      final days = [for (final w in weeks) ...weekOf(w, sunday: sunday)];
      expect(days.toSet().length, days.length);
      expect(days.where((x) => x.year == 2027).length, 365);
      expect(days.every(inPlanner), isTrue);
    });
  }

  test('February 2027 is exactly four Monday weeks', () {
    expect(monthGrid(2).length, 28);
    expect(monthGrid(2, sunday: true).length, 35);
    expect(monthGrid(5).length, 42);
  });

  test('ISO week numbers', () {
    expect(isoWeek(d(1, 1)), 53);
    expect(isoWeek(d(1, 3)), 53);
    expect(isoWeek(d(1, 4)), 1);
    expect(isoWeek(d(12, 31)), 52);
    expect(isoWeek(d(1, 2, 2028)), 52);
  });

  test('keys round trip and bad dates are refused', () {
    for (var i = 0; i < dayCount; i++) {
      final x = addDays(firstDay, i);
      expect(parseKey(keyOf(x)), x);
    }
    for (final bad in ['2027-02-29', '2027-13-01', '2027-1-1', 'x', '']) {
      expect(() => parseKey(bad), throwsFormatException, reason: bad);
    }
  });

  test('labels', () {
    expect(weekTitle(d(1, 4)), '4 – 10 Jan');
    expect(weekTitle(d(12, 28, 2026)), '28 Dec – 3 Jan');
    expect(clock(0), '12:00 AM');
    expect(clock(12 * 60 + 5), '12:05 PM');
    expect(clock(23 * 60 + 59), '11:59 PM');
    expect(clock(9 * 60, h24: true), '09:00');
  });

  test('days outside the planner clamp to its edges', () {
    expect(clampDay(d(6, 1, 2026)), firstDay);
    expect(clampDay(d(6, 1, 2030)), lastDay);
    expect(clampDay(d(6, 1)), d(6, 1));
  });
}
