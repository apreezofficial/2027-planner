import 'dart:math';

import 'days.dart';

final _random = Random.secure();
String newId() =>
    List.generate(16, (_) => _random.nextInt(36).toRadixString(36)).join();

T _get<T>(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is T) return value;
  throw FormatException('Bad "$key"', value);
}

int? _minutes(Map<String, dynamic> json, String key, int max) {
  final value = _get<int?>(json, key);
  if (value != null && (value < 0 || value > max)) {
    throw FormatException('Bad "$key"', value);
  }
  return value;
}

enum EntryType { task, event, note }

/// A task, event or note on one day.
class Entry {
  const Entry({
    required this.id,
    required this.type,
    required this.date,
    required this.title,
    this.body = '',
    this.start,
    this.end,
    this.color = 0,
    this.remind,
    this.done = false,
  });

  final String id;
  final EntryType type;
  final DateTime date;
  final String title;
  final String body;

  /// Minutes since midnight; null means no set time.
  final int? start;
  final int? end;
  final int color;

  /// Minutes before [start] to notify.
  final int? remind;
  final bool done;

  DateTime? get remindAt => start == null || remind == null
      ? null
      : DateTime(date.year, date.month, date.day, 0, start! - remind!);

  Entry copyWith({DateTime? date, bool? done}) => Entry(
    id: id,
    type: type,
    date: date ?? this.date,
    title: title,
    body: body,
    start: start,
    end: end,
    color: color,
    remind: remind,
    done: done ?? this.done,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'date': keyOf(date),
    'title': title,
    if (body.isNotEmpty) 'body': body,
    if (start != null) 'start': start,
    if (end != null) 'end': end,
    if (color != 0) 'color': color,
    if (remind != null) 'remind': remind,
    if (done) 'done': true,
  };

  factory Entry.fromJson(Map<String, dynamic> j) {
    final date = parseKey(_get(j, 'date'));
    if (!inPlanner(date)) throw FormatException('Outside 2027', j['date']);
    final type = EntryType.values.asNameMap()[_get<String>(j, 'type')];
    if (type == null) throw FormatException('Bad "type"', j['type']);
    return Entry(
      id: _get(j, 'id'),
      type: type,
      date: date,
      title: _get(j, 'title'),
      body: _get<String?>(j, 'body') ?? '',
      start: _minutes(j, 'start', 1439),
      end: _minutes(j, 'end', 1440),
      color: _get<int?>(j, 'color') ?? 0,
      remind: _minutes(j, 'remind', 60 * 24 * 7),
      done: _get<bool?>(j, 'done') ?? false,
    );
  }
}

class GoalStep {
  const GoalStep(this.title, {this.done = false});
  final String title;
  final bool done;
}

class Goal {
  const Goal({
    required this.id,
    required this.title,
    this.month,
    this.done = false,
    this.steps = const [],
  });

  final String id;
  final String title;

  /// 1–12, or null for a goal for the whole year.
  final int? month;
  final bool done;
  final List<GoalStep> steps;

  double get progress => steps.isEmpty
      ? (done ? 1 : 0)
      : steps.where((s) => s.done).length / steps.length;

  /// Ticks one step, or the goal itself when it has no steps.
  Goal toggle([int? step]) => Goal(
    id: id,
    title: title,
    month: month,
    done: step == null ? !done : done,
    steps: [
      for (var i = 0; i < steps.length; i++)
        i == step ? GoalStep(steps[i].title, done: !steps[i].done) : steps[i],
    ],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    if (month != null) 'month': month,
    if (done) 'done': true,
    if (steps.isNotEmpty)
      'steps': [
        for (final s in steps) {'title': s.title, 'done': s.done},
      ],
  };

  factory Goal.fromJson(Map<String, dynamic> j) {
    final month = _get<int?>(j, 'month');
    if (month != null && (month < 1 || month > 12)) {
      throw FormatException('Bad "month"', month);
    }
    return Goal(
      id: _get(j, 'id'),
      title: _get(j, 'title'),
      month: month,
      done: _get<bool?>(j, 'done') ?? false,
      steps: [
        for (final s in _get<List?>(j, 'steps') ?? const [])
          GoalStep(
            _get(s as Map<String, dynamic>, 'title'),
            done: _get<bool?>(s, 'done') ?? false,
          ),
      ],
    );
  }
}

class Habit {
  const Habit({
    required this.id,
    required this.name,
    this.color = 0,
    this.days = const {1, 2, 3, 4, 5, 6, 7},
    this.log = const {},
  });

  final String id;
  final String name;
  final int color;

  /// Weekdays it is due on, Monday = 1.
  final Set<int> days;

  /// Day keys it was done on.
  final Set<String> log;

  bool dueOn(DateTime d) => days.contains(d.weekday);
  bool doneOn(DateTime d) => log.contains(keyOf(d));

  /// Due days in a row up to [now]. Today only counts once it is done.
  int streak(DateTime now) {
    var count = 0;
    for (var d = now; !d.isBefore(firstDay); d = addDays(d, -1)) {
      if (doneOn(d)) {
        count++;
      } else if (dueOn(d) && d != now) {
        break;
      }
    }
    return count;
  }

  Habit toggle(DateTime d) {
    final key = keyOf(d);
    return Habit(
      id: id,
      name: name,
      color: color,
      days: days,
      log: log.contains(key) ? ({...log}..remove(key)) : {...log, key},
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (color != 0) 'color': color,
    'days': days.toList()..sort(),
    'log': log.toList()..sort(),
  };

  factory Habit.fromJson(Map<String, dynamic> j) {
    final days = _get<List>(j, 'days').cast<int>().toSet();
    if (days.isEmpty || days.any((d) => d < 1 || d > 7)) {
      throw FormatException('Bad "days"', days);
    }
    return Habit(
      id: _get(j, 'id'),
      name: _get(j, 'name'),
      color: _get<int?>(j, 'color') ?? 0,
      days: days,
      log: {
        for (final k in _get<List?>(j, 'log') ?? const [])
          keyOf(parseKey(k as String)),
      },
    );
  }
}

enum Look { system, light, dark }

class Settings {
  const Settings({
    this.look = Look.system,
    this.accent = 0xFFFF5A36,
    this.paper = 0,
    this.sundayStart = false,
    this.h24 = false,
    this.view = 1,
  });

  final Look look;
  final int accent;
  final int paper;
  final bool sundayStart;
  final bool h24;

  /// The last calendar view used, as an index into the view list.
  final int view;

  Settings copyWith({
    Look? look,
    int? accent,
    int? paper,
    bool? sundayStart,
    bool? h24,
    int? view,
  }) => Settings(
    look: look ?? this.look,
    accent: accent ?? this.accent,
    paper: paper ?? this.paper,
    sundayStart: sundayStart ?? this.sundayStart,
    h24: h24 ?? this.h24,
    view: view ?? this.view,
  );

  Map<String, dynamic> toJson() => {
    'look': look.name,
    'accent': accent,
    'paper': paper,
    'sundayStart': sundayStart,
    'h24': h24,
    'view': view,
  };

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
    look: Look.values.asNameMap()[_get<String?>(j, 'look')] ?? Look.system,
    accent: (_get<int?>(j, 'accent') ?? 0xFFFF5A36) | 0xFF000000,
    paper: _get<int?>(j, 'paper') ?? 0,
    sundayStart: _get<bool?>(j, 'sundayStart') ?? false,
    h24: _get<bool?>(j, 'h24') ?? false,
    view: (_get<int?>(j, 'view') ?? 1).clamp(0, 3),
  );
}
