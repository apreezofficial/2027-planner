import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/days.dart';
import '../core/models.dart';
import '../core/schedule.dart';
import 'calendar_views.dart';
import 'editor.dart';
import 'theme.dart';
import 'widgets.dart';

class DayView extends StatelessWidget {
  const DayView({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    return Column(
      children: [
        if (!isWide(context)) const _WeekStrip(),
        Expanded(
          child: PeriodPager(
            count: dayCount,
            index: daysBetween(firstDay, store.selected),
            onIndex: (i) => store.select(addDays(firstDay, i)),
            builder: (_, i) => _DayPage(addDays(firstDay, i)),
          ),
        ),
      ],
    );
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip();

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final now = today();
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Row(
        children: [
          for (final d in weekOf(store.selected, sunday: store.sunday))
            Expanded(
              child: Semantics(
                button: true,
                selected: d == store.selected,
                label: longDate(d),
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => store.select(d),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 58,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: d == store.selected ? p.accent : p.card,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          shortWeekday(d.weekday)[0],
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: 12,
                            color: d == store.selected ? p.onAccent : p.muted,
                          ),
                        ),
                        Text(
                          '${d.day}',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: d == store.selected
                                ? p.onAccent
                                : d == now
                                ? p.accentText
                                : p.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayPage extends StatelessWidget {
  const _DayPage(this.day);
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final entries = store.on(day);
    final habits = store.habits.where((h) => h.dueOn(day)).toList();
    final late = day == today() ? store.unfinishedBefore(day) : const <Entry>[];
    final top = [
      if (late.isNotEmpty) _CarryOver(late, day),
      if (habits.isNotEmpty) _HabitRow(habits, day),
      for (final e in entries)
        if (e.start == null) EntryTile(e, key: ValueKey(e.id)),
      _QuickAdd(day),
    ];
    final timeline = _Timeline(day, entries);
    if (isWide(context)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 0, 12, 24),
              children: top,
            ),
          ),
          Expanded(
            flex: 6,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 24, 24),
              child: timeline,
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
      children: [...top, const SizedBox(height: 10), timeline],
    );
  }
}

class _CarryOver extends StatelessWidget {
  const _CarryOver(this.late, this.day);
  final List<Entry> late;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final store = Planner.read(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.only(left: 16, right: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.line, width: 1.4),
      ),
      child: Row(
        children: [
          Expanded(child: Text('${late.length} unfinished')),
          TextButton(
            onPressed: () {
              store.putEntries([for (final e in late) e.copyWith(date: day)]);
              toast(
                context,
                'Moved to today',
                undo: () => store.putEntries(late),
              );
            },
            child: const Text('Move to today'),
          ),
        ],
      ),
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow(this.habits, this.day);
  final List<Habit> habits;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final store = Planner.read(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final h in habits)
            Semantics(
              checked: h.doneOn(day),
              enabled: true,
              button: true,
              child: Material(
                color: h.doneOn(day) ? p.tint(p.mark(h.color), .3) : p.card,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => store.putHabit(h.toggle(day)),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          h.doneOn(day)
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          size: 20,
                          color: p.mark(h.color),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            h.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Type and press return; the field stays open for the next task.
class _QuickAdd extends StatefulWidget {
  const _QuickAdd(this.day);
  final DateTime day;

  @override
  State<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<_QuickAdd> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final title = _text.text.trim();
    if (title.isEmpty) {
      _focus.unfocus();
      return;
    }
    Planner.read(context).putEntry(
      Entry(id: newId(), type: EntryType.task, date: widget.day, title: title),
    );
    _text.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Row(
      children: [
        SizedBox(
          width: 44,
          child: Icon(Icons.add_rounded, size: 22, color: p.muted),
        ),
        Expanded(
          child: TextField(
            key: const Key('quick-add'),
            controller: _text,
            focusNode: _focus,
            style: Theme.of(context).textTheme.bodyLarge,
            decoration: const InputDecoration(hintText: 'Add task'),
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onEditingComplete: _add,
            onTapOutside: (_) => _focus.unfocus(),
          ),
        ),
      ],
    );
  }
}

class _Timeline extends StatefulWidget {
  const _Timeline(this.day, this.entries);
  final DateTime day;
  final List<Entry> entries;

  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  static const _hour = 56.0;
  static const _gutter = 58.0;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    if (widget.day == today()) {
      _clock = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final h24 = store.settings.h24;
    final text = Theme.of(context).textTheme;
    final placed = placeEntries(widget.entries);
    final from = placed.fold(7, (h, e) => min(h, e.entry.start! ~/ 60));
    const to = 24;
    double y(int minutes) => 10 + (minutes / 60 - from) * _hour;
    final now = DateTime.now();
    final minute = now.hour * 60 + now.minute;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - _gutter;
        return SizedBox(
          height: y(to * 60) + 4,
          child: Stack(
            children: [
              for (var h = from; h < to; h++) ...[
                Positioned(
                  top: y(h * 60) - 9,
                  left: 0,
                  width: _gutter - 8,
                  child: Text(
                    h24
                        ? '${h.toString().padLeft(2, '0')}:00'
                        : '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'AM' : 'PM'}',
                    textScaler: TextScaler.noScaling,
                    style: text.bodySmall!.copyWith(fontSize: 12),
                  ),
                ),
                Positioned(
                  top: y(h * 60),
                  left: _gutter,
                  right: 0,
                  height: _hour,
                  child: Semantics(
                    button: true,
                    label: 'Add at ${clock(h * 60, h24: h24)}',
                    child: InkWell(
                      onTap: () => editEntry(
                        context,
                        date: widget.day,
                        start: h * 60,
                        type: EntryType.event,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: p.line)),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              for (final item in placed)
                Positioned(
                  top: y(item.entry.start!) + 1,
                  left: _gutter + width * item.column / item.columns,
                  width: width / item.columns - 3,
                  height: max(
                    27,
                    (endOf(item.entry) - item.entry.start!) / 60 * _hour - 2,
                  ),
                  child: _Block(item.entry),
                ),
              if (widget.day == today() && minute >= from * 60)
                Positioned(
                  top: y(minute) - 4,
                  left: _gutter - 8,
                  right: 0,
                  child: IgnorePointer(
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: p.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(child: Container(height: 2, color: p.accent)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Block extends StatelessWidget {
  const _Block(this.e);
  final Entry e;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final color = p.mark(e.color);
    final style = TextStyle(
      fontSize: 14,
      height: 1.25,
      fontWeight: FontWeight.w600,
      color: e.done ? p.muted : p.ink,
      decoration: e.done ? TextDecoration.lineThrough : null,
    );
    return Material(
      color: p.tint(color, .24),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => editEntry(context, entry: e),
        child: LayoutBuilder(
          builder: (context, box) => Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: Text(
                          e.title,
                          maxLines: box.maxHeight > 60 ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          textScaler: TextScaler.noScaling,
                          style: style,
                        ),
                      ),
                      if (box.maxHeight >= 44)
                        Text(
                          entryTime(e, store.settings.h24),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                    ],
                  ),
                ),
              ),
              if (e.type == EntryType.task && box.maxWidth > 90)
                SizedBox(
                  width: 40,
                  child: OverflowBox(
                    minWidth: 0,
                    minHeight: 0,
                    maxHeight: 44,
                    maxWidth: 44,
                    child: Tick(
                      e.done,
                      color,
                      () => store.putEntry(e.copyWith(done: !e.done)),
                      label: e.title,
                      size: 20,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
