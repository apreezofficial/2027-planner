import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:planner2027/core/backup.dart';
import 'package:planner2027/core/days.dart';
import 'package:planner2027/core/models.dart';
import 'package:planner2027/core/schedule.dart';
import 'package:planner2027/core/storage.dart';
import 'package:planner2027/core/store.dart';

final jan4 = DateTime.utc(2027, 1, 4);

Entry entry(
  String id, {
  EntryType type = EntryType.task,
  DateTime? date,
  int? start,
  int? end,
  int? remind,
  bool done = false,
  String? title,
}) => Entry(
  id: id,
  type: type,
  date: date ?? jan4,
  title: title ?? id,
  start: start,
  end: end,
  remind: remind,
  done: done,
);

final sample = PlannerData(
  entries: [
    Entry(
      id: 'a',
      type: EntryType.event,
      date: DateTime.utc(2027, 12, 31),
      title: 'Party 🎉 "quoted"',
      body: 'line one\nline two',
      start: 1200,
      end: 1440,
      color: 3,
      remind: 60,
    ),
    entry('b', done: true),
    entry('c', type: EntryType.note),
  ],
  goals: const [
    Goal(
      id: 'g',
      title: 'Read',
      month: 3,
      steps: [GoalStep('One', done: true), GoalStep('Two')],
    ),
    Goal(id: 'y', title: 'Save', done: true),
  ],
  habits: const [
    Habit(id: 'h', name: 'Run', color: 2, days: {1, 3, 5}, log: {'2027-01-04'}),
  ],
  settings: const Settings(
    look: Look.dark,
    accent: 0xFF123456,
    paper: 4,
    sundayStart: true,
    h24: true,
    view: 2,
  ),
);

void main() {
  late Directory dir;
  late Storage storage;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('planner');
    storage = Storage(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File file(String name) => File('${dir.path}/$name');

  group('saving', () {
    test('everything comes back the same', () async {
      await storage.save(sample);
      expect((await Storage(dir).load()).encode(), sample.encode());
    });

    test('a new planner is empty', () async {
      expect((await storage.load()).isEmpty, isTrue);
    });

    test(
      'a damaged file falls back to the previous save and is kept',
      () async {
        await storage.save(sample);
        await storage.save(const PlannerData());
        file('planner.json').writeAsStringSync('{"app":"planner-2027","ver');
        expect((await storage.load()).encode(), sample.encode());
        expect(dir.listSync().any((f) => f.path.contains('.damaged-')), isTrue);
      },
    );

    test('quick saves land in order', () async {
      await Future.wait([
        for (var i = 0; i < 20; i++)
          storage.save(PlannerData(entries: [entry('$i')])),
      ]);
      expect((await storage.load()).entries.single.id, '19');
    });

    test('store changes reach the disk', () async {
      final store = PlannerStore(storage, const PlannerData());
      store.putEntry(entry('x'));
      await store.save();
      expect((await Storage(dir).load()).entries.single.id, 'x');
      store.removeEntry('x');
      await store.save();
      expect((await Storage(dir).load()).isEmpty, isTrue);
      store.dispose();
    });

    test('a failed save is reported', () async {
      final blocked = File('${dir.path}/blocked')..writeAsStringSync('');
      final store = PlannerStore(
        Storage(Directory(blocked.path)),
        const PlannerData(),
      );
      await store.save();
      expect(store.saveFailed, isTrue);
      store.dispose();
    });
  });

  group('backup', () {
    test('refuses anything that is not a whole planner', () {
      final good = sample.encode();
      for (final bad in [
        '',
        '[]',
        '{}',
        'hello',
        good.substring(0, good.length - 5),
        good.replaceFirst('"version":1', '"version":2'),
        good.replaceFirst('2027-12-31', '2027-02-30'),
        good.replaceFirst('2027-12-31', '2031-02-03'),
        good.replaceFirst('"start":1200', '"start":"8pm"'),
        good.replaceFirst('"start":1200', '"start":9000'),
        good.replaceFirst('"type":"event"', '"type":"thing"'),
        good.replaceFirst('"days":[1,3,5]', '"days":["Mon"]'),
      ]) {
        expect(
          () => PlannerData.decode(bad),
          throwsFormatException,
          reason: bad,
        );
      }
    });

    test('merge keeps both sides; replace does not', () async {
      final store = PlannerStore(
        storage,
        PlannerData(
          entries: [
            entry('mine'),
            entry('b', title: 'old'),
          ],
          habits: const [
            Habit(id: 'h', name: 'Run', log: {'2027-01-02'}),
          ],
        ),
      );
      await store.import(sample, replace: false);
      expect(store.entries.map((e) => e.id).toSet(), {'mine', 'a', 'b', 'c'});
      expect(store.entries.firstWhere((e) => e.id == 'b').title, 'b');
      expect(store.habits.single.log, {'2027-01-02', '2027-01-04'});
      expect(store.settings.look, Look.system);

      await store.import(sample, replace: true);
      expect(store.data.encode(), sample.encode());
      expect((await Storage(dir).load()).encode(), sample.encode());
      store.dispose();
    });
  });

  group('planner', () {
    test('a day lists untimed entries first, then by time', () {
      final store = PlannerStore(
        storage,
        PlannerData(
          entries: [
            entry('late', start: 900),
            entry('any1'),
            entry('early', start: 480),
            entry('any2'),
          ],
        ),
      );
      expect(store.on(jan4).map((e) => e.id), [
        'any1',
        'any2',
        'early',
        'late',
      ]);
      expect(store.on(addDays(jan4, 1)), isEmpty);
    });

    test('unfinished tasks exclude done tasks, events and notes', () {
      final store = PlannerStore(
        storage,
        PlannerData(
          entries: [
            entry('open'),
            entry('done', done: true),
            entry('event', type: EntryType.event),
            entry('today', date: addDays(jan4, 1)),
          ],
        ),
      );
      expect(store.unfinishedBefore(addDays(jan4, 1)).map((e) => e.id), [
        'open',
      ]);
    });

    test('search finds words in any order across everything', () {
      final store = PlannerStore(storage, sample);
      expect(store.search('TWO party').single.entry!.id, 'a');
      expect(store.search('two').length, 2);
      expect(store.search('run').single.habit!.id, 'h');
      expect(store.search('  '), isEmpty);
      expect(store.search('zzz'), isEmpty);
    });

    test('stepping stops at the ends of the year', () {
      final store = PlannerStore(storage, const PlannerData(), now: jan4);
      store.setView(PlannerView.month);
      store.step(-1);
      expect(store.shownMonth, 1);
      store.select(DateTime.utc(2027, 12, 31));
      store.step(1);
      expect(store.shownMonth, 12);
      store.setView(PlannerView.day);
      for (var i = 0; i < 10; i++) {
        store.step(1);
      }
      expect(store.selected, lastDay);
      store.dispose();
    });

    test('streaks skip days off and forgive an unticked today', () {
      const habit = Habit(
        id: 'h',
        name: 'Run',
        days: {1, 3, 5},
        log: {'2027-01-04', '2027-01-06', '2027-01-08'},
      );
      expect(habit.streak(DateTime.utc(2027, 1, 8)), 3);
      expect(habit.streak(DateTime.utc(2027, 1, 11)), 3);
      expect(habit.streak(DateTime.utc(2027, 1, 12)), 0);
      expect(habit.toggle(jan4).streak(DateTime.utc(2027, 1, 8)), 2);
    });

    test('goal progress follows its steps', () {
      final goal = sample.goals.first;
      expect(goal.progress, .5);
      expect(goal.toggle(1).progress, 1);
      expect(sample.goals.last.toggle().progress, 0);
    });
  });

  group('schedule', () {
    test('overlapping entries share the width', () {
      final placed = {
        for (final p in placeEntries([
          entry('a', start: 540, end: 660),
          entry('b', start: 600, end: 720),
          entry('c', start: 660, end: 700),
          entry('d', start: 800),
          entry('untimed'),
        ]))
          p.entry.id: (p.column, p.columns),
      };
      expect(placed, {'a': (0, 2), 'b': (1, 2), 'c': (0, 2), 'd': (0, 1)});
    });

    test('reminders: soonest first, none past or done', () {
      final now = DateTime(2027, 1, 4, 9);
      final list = upcomingReminders([
        entry('later', start: 900, remind: 0),
        entry('soon', start: 600, remind: 10),
        entry('past', start: 540, remind: 10),
        entry('done', start: 600, remind: 0, done: true),
        entry('silent', start: 600),
      ], now);
      expect(list.map((e) => e.id), ['soon', 'later']);
      expect(list.first.remindAt, DateTime(2027, 1, 4, 9, 50));
      expect(
        entry('x', start: 60, remind: 1440).remindAt,
        DateTime(2027, 1, 3, 1),
      );
    });

    test('never more than iOS allows', () {
      final many = [
        for (var i = 0; i < 200; i++)
          entry('$i', date: addDays(jan4, i), start: 600, remind: 0),
      ];
      expect(upcomingReminders(many, DateTime(2027)).length, lessThan(64));
    });
  });
}
