import 'dart:async';

import 'package:flutter/foundation.dart';

import 'backup.dart';
import 'days.dart';
import 'models.dart';
import 'storage.dart';

enum PlannerView { year, month, week, day, goals, habits }

class SearchHit {
  const SearchHit(this.title, {this.entry, this.goal, this.habit});
  final String title;
  final Entry? entry;
  final Goal? goal;
  final Habit? habit;
}

/// The planner's state. Screens read from it and every change saves itself.
class PlannerStore extends ChangeNotifier {
  PlannerStore(this._storage, PlannerData data, {DateTime? now})
    : selected = clampDay(now ?? today()) {
    _apply(data);
    view = PlannerView.values[settings.view];
  }

  final Storage _storage;
  final Map<String, Entry> _entries = {};
  final Map<String, Goal> _goals = {};
  final Map<String, Habit> _habits = {};
  final Map<String, List<Entry>> _byDay = {};
  Timer? _saveTimer;

  Settings settings = const Settings();
  DateTime selected;
  PlannerView view = PlannerView.month;

  /// True after a save fails, until one works.
  bool saveFailed = false;

  /// Called when entries change, so reminders can be rescheduled.
  VoidCallback? onEntriesChanged;

  Iterable<Entry> get entries => _entries.values;
  List<Goal> get goals => _goals.values.toList();
  List<Habit> get habits => _habits.values.toList();
  bool get sunday => settings.sundayStart;

  PlannerData get data => PlannerData(
    entries: _entries.values.toList(),
    goals: goals,
    habits: habits,
    settings: settings,
  );

  /// Untimed entries first, then by time.
  List<Entry> on(DateTime day) => _byDay[keyOf(day)] ?? const [];

  /// Open tasks from before [day].
  List<Entry> unfinishedBefore(DateTime day) => [
    for (final e in _entries.values)
      if (e.type == EntryType.task && !e.done && e.date.isBefore(day)) e,
  ];

  void _apply(PlannerData data) {
    _entries
      ..clear()
      ..addAll({for (final e in data.entries) e.id: e});
    _goals
      ..clear()
      ..addAll({for (final g in data.goals) g.id: g});
    _habits
      ..clear()
      ..addAll({for (final h in data.habits) h.id: h});
    settings = data.settings;
    _index();
  }

  void _index() {
    _byDay.clear();
    for (final e in _entries.values) {
      (_byDay[keyOf(e.date)] ??= []).add(e);
    }
    for (final list in _byDay.values) {
      // List.sort isn't stable, so ties keep the order they were added in.
      final order = {for (var i = 0; i < list.length; i++) list[i].id: i};
      list.sort((a, b) {
        final byTime = (a.start ?? -1).compareTo(b.start ?? -1);
        return byTime != 0 ? byTime : order[a.id]!.compareTo(order[b.id]!);
      });
    }
  }

  void _changed({bool entries = false}) {
    if (entries) {
      _index();
      onEntriesChanged?.call();
    }
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), save);
  }

  Future<void> save() async {
    _saveTimer?.cancel();
    var failed = false;
    try {
      await _storage.save(data);
    } on Exception {
      failed = true;
    }
    if (failed != saveFailed) {
      saveFailed = failed;
      notifyListeners();
    }
  }

  void putEntry(Entry e) => putEntries([e]);
  void putEntries(Iterable<Entry> list) {
    for (final e in list) {
      _entries[e.id] = e;
    }
    _changed(entries: true);
  }

  void removeEntry(String id) {
    _entries.remove(id);
    _changed(entries: true);
  }

  void putGoal(Goal g) {
    _goals[g.id] = g;
    _changed();
  }

  void removeGoal(String id) {
    _goals.remove(id);
    _changed();
  }

  void putHabit(Habit h) {
    _habits[h.id] = h;
    _changed();
  }

  void removeHabit(String id) {
    _habits.remove(id);
    _changed();
  }

  void setSettings(Settings s) {
    settings = s;
    _changed();
  }

  Future<void> import(PlannerData incoming, {required bool replace}) async {
    _apply(replace ? incoming : data.merge(incoming));
    _changed(entries: true);
    await save();
  }

  void select(DateTime day, {PlannerView? show}) {
    selected = clampDay(day);
    show == null ? notifyListeners() : setView(show);
  }

  void setView(PlannerView v) {
    view = v;
    if (v.index < 4 && settings.view != v.index) {
      settings = settings.copyWith(view: v.index);
      _changed();
    } else {
      notifyListeners();
    }
  }

  /// Moves one year page, month, week or day.
  void step(int by) {
    switch (view) {
      case PlannerView.month:
        final month = (shownMonth + by).clamp(1, 12);
        if (month != shownMonth) showMonth(month);
      case PlannerView.week:
        final next = addDays(selected, 7 * by);
        if (inPlanner(next)) select(next);
      case PlannerView.day:
        select(addDays(selected, by));
      default:
    }
  }

  /// The month on screen; days just outside 2027 belong to the nearest one.
  int get shownMonth => selected.year < plannerYear
      ? 1
      : selected.year > plannerYear
      ? 12
      : selected.month;

  void showMonth(int month) {
    final now = today();
    select(
      now.year == plannerYear && now.month == month
          ? now
          : DateTime.utc(plannerYear, month),
    );
  }

  /// Every word must appear, in any order.
  List<SearchHit> search(String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    if (words.isEmpty) return const [];
    bool match(String text) {
      final t = text.toLowerCase();
      return words.every(t.contains);
    }

    final found =
        [
          for (final e in _entries.values)
            if (match('${e.title} ${e.body}')) e,
        ]..sort((a, b) {
          final byDay = a.date.compareTo(b.date);
          return byDay != 0 ? byDay : (a.start ?? -1).compareTo(b.start ?? -1);
        });
    return [
      for (final g in _goals.values)
        if (match([g.title, ...g.steps.map((s) => s.title)].join(' ')))
          SearchHit(g.title, goal: g),
      for (final h in _habits.values)
        if (match(h.name)) SearchHit(h.name, habit: h),
      for (final e in found) SearchHit(e.title, entry: e),
    ];
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }
}
