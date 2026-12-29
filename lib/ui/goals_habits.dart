import 'dart:math';

import 'package:flutter/material.dart';

import '../core/days.dart';
import '../core/models.dart';
import 'editor.dart';
import 'theme.dart';
import 'widgets.dart';

/// Cards in one column on phones and two on wide windows.
class _Cards extends StatelessWidget {
  const _Cards(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 760 ? 2 : 1;
      const gap = 10.0;
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final c in children) SizedBox(width: width, child: c)],
      );
    },
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.of(context).card,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: child),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 80),
      child: TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 24),
        label: Text(label),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          textStyle: Theme.of(context).textTheme.titleMedium,
        ),
      ),
    ),
  );
}

EdgeInsets _pagePadding(BuildContext context) => isWide(context)
    ? const EdgeInsets.fromLTRB(24, 0, 24, 24)
    : const EdgeInsets.fromLTRB(16, 4, 16, 88);

class GoalsView extends StatelessWidget {
  const GoalsView({super.key});

  @override
  Widget build(BuildContext context) {
    final goals = Planner.of(context).goals;
    if (goals.isEmpty) {
      return _Empty(Icons.flag_outlined, 'Add a goal', () => editGoal(context));
    }
    return ListView(
      padding: _pagePadding(context),
      children: [
        for (final month in [null, for (var m = 1; m <= 12; m++) m])
          if (goals.any((g) => g.month == month)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 0, 8),
              child: Text(
                month == null ? 'This year' : monthNames[month - 1],
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            _Cards([
              for (final g in goals)
                if (g.month == month) _GoalCard(g, key: ValueKey(g.id)),
            ]),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard(this.g, {super.key});
  final Goal g;

  @override
  Widget build(BuildContext context) {
    final store = Planner.read(context);
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final complete = g.progress == 1;
    return _Card(
      onTap: () => editGoal(context, g),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 8, 16, 8),
        child: Column(
          children: [
            Row(
              children: [
                if (g.steps.isEmpty)
                  Tick(
                    g.done,
                    p.accent,
                    () => store.putGoal(g.toggle()),
                    label: g.title,
                  )
                else
                  SizedBox.square(
                    dimension: 44,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: CircularProgressIndicator(
                        value: g.progress,
                        strokeWidth: 5,
                        strokeCap: StrokeCap.round,
                        color: p.accent,
                        backgroundColor: p.line,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    g.title,
                    style: text.titleMedium!.copyWith(
                      color: complete ? p.muted : p.ink,
                    ),
                  ),
                ),
                if (g.steps.isNotEmpty)
                  Text(
                    '${g.steps.where((s) => s.done).length}/${g.steps.length}',
                    style: text.bodySmall,
                  ),
              ],
            ),
            for (var i = 0; i < g.steps.length; i++)
              Row(
                children: [
                  Tick(
                    g.steps[i].done,
                    p.accent,
                    () => store.putGoal(g.toggle(i)),
                    label: g.steps[i].title,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      g.steps[i].title,
                      style: text.bodyLarge!.copyWith(
                        color: g.steps[i].done ? p.muted : p.ink,
                        decoration: g.steps[i].done
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> editGoal(BuildContext context, [Goal? goal]) =>
    showPanel(context, _GoalEditor(goal, context));

class _GoalEditor extends StatefulWidget {
  const _GoalEditor(this.goal, this.page);
  final Goal? goal;
  final BuildContext page;

  @override
  State<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<_GoalEditor> {
  late final _title = TextEditingController(text: widget.goal?.title);
  late final _steps = [
    for (final s in widget.goal?.steps ?? const <GoalStep>[])
      (TextEditingController(text: s.title), s.done),
  ];
  late int? _month = widget.goal?.month;

  @override
  void dispose() {
    _title.dispose();
    for (final (c, _) in _steps) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isNotEmpty) {
      Planner.read(context).putGoal(
        Goal(
          id: widget.goal?.id ?? newId(),
          title: title,
          month: _month,
          done: widget.goal?.done ?? false,
          steps: [
            for (final (c, done) in _steps)
              if (c.text.trim().isNotEmpty) GoalStep(c.text.trim(), done: done),
          ],
        ),
      );
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, isWide(context) ? 20 : 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('title'),
            controller: _title,
            autofocus: widget.goal == null,
            style: text.titleMedium!.copyWith(fontSize: 21),
            decoration: const InputDecoration(hintText: 'Goal'),
            textCapitalization: TextCapitalization.sentences,
          ),
          for (final step in _steps)
            Row(
              children: [
                Icon(
                  Icons.subdirectory_arrow_right_rounded,
                  size: 18,
                  color: p.muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: step.$1,
                    autofocus: step.$1.text.isEmpty,
                    style: text.bodyLarge,
                    decoration: const InputDecoration(hintText: 'Step'),
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => _addStep(),
                  ),
                ),
                RoundButton(
                  Icons.close_rounded,
                  'Remove step',
                  () => setState(() => _steps.remove(step)),
                ),
              ],
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addStep,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Step'),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in [null, for (var m = 1; m <= 12; m++) m])
                _Chip(
                  m == null ? 'Year' : shortMonth(m),
                  _month == m,
                  () => setState(() => _month = m),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              if (widget.goal case final goal?) ...[
                RoundButton(Icons.delete_outline_rounded, 'Delete', () {
                  final store = Planner.read(context);
                  Navigator.pop(context);
                  store.removeGoal(goal.id);
                  toast(
                    widget.page,
                    'Deleted',
                    undo: () => store.putGoal(goal),
                  );
                }),
                const SizedBox(width: 8),
              ],
              Expanded(child: SaveButton(_save)),
            ],
          ),
        ],
      ),
    );
  }

  void _addStep() =>
      setState(() => _steps.add((TextEditingController(), false)));
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.selected, this.onTap);
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? p.accent : p.card,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium!
                  .copyWith(color: selected ? p.onAccent : p.ink),
            ),
          ),
        ),
      ),
    );
  }
}

class HabitsView extends StatelessWidget {
  const HabitsView({super.key});

  @override
  Widget build(BuildContext context) {
    final habits = Planner.of(context).habits;
    if (habits.isEmpty) {
      return _Empty(
        Icons.repeat_rounded,
        'Add a habit',
        () => editHabit(context),
      );
    }
    return ListView(
      padding: _pagePadding(context),
      children: [
        _Cards([for (final h in habits) _HabitCard(h, key: ValueKey(h.id))]),
      ],
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard(this.h, {super.key});
  final Habit h;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final color = p.mark(h.color);
    final now = clampDay(today());
    final streak = h.streak(now);
    return _Card(
      onTap: () => editHabit(context, h),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(h.name, style: text.titleMedium)),
                if (streak > 0) ...[
                  Icon(
                    Icons.local_fire_department_rounded,
                    size: 18,
                    color: color,
                  ),
                  const SizedBox(width: 3),
                  Text('$streak', style: text.labelMedium),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final d in weekOf(now, sunday: store.sunday))
                  Expanded(
                    child: Column(
                      children: [
                        ExcludeSemantics(
                          child: Text(
                            shortWeekday(d.weekday)[0],
                            style: text.bodySmall!.copyWith(
                              fontWeight: d == now ? FontWeight.w800 : null,
                              color: d == now ? p.ink : p.muted,
                            ),
                          ),
                        ),
                        Opacity(
                          opacity: d.isAfter(now)
                              ? .3
                              : h.dueOn(d)
                              ? 1
                              : .5,
                          child: Tick(
                            h.doneOn(d),
                            color,
                            d.isAfter(now)
                                ? null
                                : () => store.putHabit(h.toggle(d)),
                            label: '${h.name}, ${longDate(d)}',
                            size: 28,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, box) => CustomPaint(
                size: Size(box.maxWidth, box.maxWidth / 53 * 7),
                painter: _YearDots(h, store.sunday, color, p),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every day of 2027 as one small square, filled when the habit was done.
class _YearDots extends CustomPainter {
  _YearDots(this.h, this.sunday, this.color, this.p);
  final Habit h;
  final bool sunday;
  final Color color;
  final Palette p;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 53;
    final gap = min(2.0, cell * .22);
    final empty = Paint()..color = p.ink.withValues(alpha: .09);
    final full = Paint()..color = color;
    final weeks = plannerWeeks(sunday: sunday);
    for (var w = 0; w < weeks.length; w++) {
      for (var i = 0; i < 7; i++) {
        final d = addDays(weeks[w], i);
        final done = h.doneOn(d);
        if (d.year != plannerYear && !done) continue;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * cell, i * cell, cell - gap, cell - gap),
            Radius.circular(cell * .25),
          ),
          done ? full : empty,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_YearDots old) =>
      old.h != h || old.sunday != sunday || old.p != p;
}

Future<void> editHabit(BuildContext context, [Habit? habit]) =>
    showPanel(context, _HabitEditor(habit, context));

class _HabitEditor extends StatefulWidget {
  const _HabitEditor(this.habit, this.page);
  final Habit? habit;
  final BuildContext page;

  @override
  State<_HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends State<_HabitEditor> {
  late final _name = TextEditingController(text: widget.habit?.name);
  late var _color = widget.habit?.color ?? 0;
  late var _days = widget.habit?.days ?? const {1, 2, 3, 4, 5, 6, 7};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isNotEmpty) {
      Planner.read(context).putHabit(
        Habit(
          id: widget.habit?.id ?? newId(),
          name: name,
          color: _color,
          days: _days,
          log: widget.habit?.log ?? const {},
        ),
      );
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, isWide(context) ? 20 : 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('title'),
            controller: _name,
            autofocus: widget.habit == null,
            style: Theme.of(context).textTheme.titleMedium!
                .copyWith(fontSize: 21),
            decoration: const InputDecoration(hintText: 'Habit'),
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var d = 1; d <= 7; d++)
                _Chip(shortWeekday(d), _days.contains(d), () {
                  final next = {..._days};
                  next.contains(d) ? next.remove(d) : next.add(d);
                  if (next.isNotEmpty) setState(() => _days = next);
                }),
            ],
          ),
          const SizedBox(height: 12),
          Swatches(p.marks, _color, (i) => setState(() => _color = i)),
          const SizedBox(height: 14),
          Row(
            children: [
              if (widget.habit case final habit?) ...[
                RoundButton(Icons.delete_outline_rounded, 'Delete', () {
                  final store = Planner.read(context);
                  Navigator.pop(context);
                  store.removeHabit(habit.id);
                  toast(
                    widget.page,
                    'Deleted',
                    undo: () => store.putHabit(habit),
                  );
                }),
                const SizedBox(width: 8),
              ],
              Expanded(child: SaveButton(_save)),
            ],
          ),
        ],
      ),
    );
  }
}
