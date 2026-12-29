import 'models.dart';

const defaultLength = 60;

class Placed {
  const Placed(this.entry, this.column, this.columns);
  final Entry entry;
  final int column;
  final int columns;
}

int endOf(Entry e) {
  final end = e.end;
  if (end != null && end > e.start!) return end;
  return (e.start! + defaultLength).clamp(0, 1440);
}

/// Lays timed entries side by side wherever they overlap.
List<Placed> placeEntries(List<Entry> entries) {
  final timed = [
    for (final e in entries)
      if (e.start != null) e,
  ]..sort((a, b) => a.start!.compareTo(b.start!));
  final out = <Placed>[];
  var group = <(Entry, int)>[];
  var columnEnds = <int>[];
  var groupEnd = 0;

  void close() {
    for (final (e, c) in group) {
      out.add(Placed(e, c, columnEnds.length));
    }
    group = [];
    columnEnds = [];
  }

  for (final e in timed) {
    if (e.start! >= groupEnd) close();
    var column = columnEnds.indexWhere((end) => end <= e.start!);
    if (column < 0) {
      column = columnEnds.length;
      columnEnds.add(0);
    }
    // Very short entries still need room to be read.
    final end = endOf(e) < e.start! + 30 ? e.start! + 30 : endOf(e);
    columnEnds[column] = end;
    if (group.isEmpty || end > groupEnd) groupEnd = end;
    group.add((e, column));
  }
  close();
  return out;
}

/// The soonest [limit] reminders still to come.
List<Entry> upcomingReminders(
  Iterable<Entry> entries,
  DateTime now, {
  int limit = 60,
}) {
  final due = [
    for (final e in entries)
      if (!e.done && (e.remindAt?.isAfter(now) ?? false)) e,
  ]..sort((a, b) => a.remindAt!.compareTo(b.remindAt!));
  return due.take(limit).toList();
}
