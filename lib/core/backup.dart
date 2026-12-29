import 'dart:convert';

import 'models.dart';

const _app = 'planner-2027';
const _version = 1;

/// Everything the planner holds. The same JSON is the save file and the backup.
class PlannerData {
  const PlannerData({
    this.entries = const [],
    this.goals = const [],
    this.habits = const [],
    this.settings = const Settings(),
  });

  final List<Entry> entries;
  final List<Goal> goals;
  final List<Habit> habits;
  final Settings settings;

  bool get isEmpty => entries.isEmpty && goals.isEmpty && habits.isEmpty;

  String encode() => jsonEncode({
    'app': _app,
    'version': _version,
    'settings': settings.toJson(),
    'entries': [for (final e in entries) e.toJson()],
    'goals': [for (final g in goals) g.toJson()],
    'habits': [for (final h in habits) h.toJson()],
  });

  /// Throws [FormatException] unless the whole file is readable, so a damaged
  /// backup can never be half imported.
  factory PlannerData.decode(String text) {
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      if (json['app'] != _app) throw const FormatException('Not a planner');
      if ((json['version'] as int) > _version) {
        throw const FormatException('Made by a newer version');
      }
      List<T> all<T>(String key, T Function(Map<String, dynamic>) read) => [
        for (final item in json[key] as List)
          read(item as Map<String, dynamic>),
      ];
      return PlannerData(
        entries: all('entries', Entry.fromJson),
        goals: all('goals', Goal.fromJson),
        habits: all('habits', Habit.fromJson),
        settings: Settings.fromJson(json['settings'] as Map<String, dynamic>),
      );
    } on TypeError {
      throw const FormatException('Damaged planner file');
    }
  }

  /// Adds [other] to this; where both have the same item, [other] wins, except
  /// that habit days ticked on either side are kept.
  PlannerData merge(PlannerData other) {
    final logs = {for (final h in habits) h.id: h.log};
    return PlannerData(
      entries: _join(entries, other.entries, (e) => e.id),
      goals: _join(goals, other.goals, (g) => g.id),
      habits: _join(habits, [
        for (final h in other.habits)
          Habit(
            id: h.id,
            name: h.name,
            color: h.color,
            days: h.days,
            log: {...?logs[h.id], ...h.log},
          ),
      ], (h) => h.id),
      settings: settings,
    );
  }

  static List<T> _join<T>(List<T> a, List<T> b, String Function(T) id) => {
    for (final x in a) id(x): x,
    for (final x in b) id(x): x,
  }.values.toList();
}
