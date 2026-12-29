import 'dart:math';

import 'package:flutter/material.dart';

import '../core/days.dart';
import '../core/models.dart';
import '../core/store.dart';
import 'editor.dart';
import 'theme.dart';
import 'widgets.dart';

/// One entry in a list.
class EntryTile extends StatelessWidget {
  const EntryTile(this.entry, {super.key, this.dense = false});
  final Entry entry;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final color = p.mark(entry.color);
    final time = entry.start == null
        ? ''
        : clock(entry.start!, h24: store.settings.h24);
    final task = entry.type == EntryType.task;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: entry.type == EntryType.event ? p.tint(color) : p.card,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => editEntry(context, entry: entry),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                if (task)
                  Tick(
                    entry.done,
                    color,
                    () => store.putEntry(entry.copyWith(done: !entry.done)),
                    label: entry.title,
                  )
                else
                  SizedBox(
                    width: 44,
                    child: entry.type == EntryType.note
                        ? Icon(Icons.notes_rounded, size: 20, color: color)
                        : Center(
                            child: Container(
                              width: 5,
                              height: 26,
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.title,
                          maxLines: dense ? 1 : 3,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyLarge!.copyWith(
                            color: entry.done ? p.muted : p.ink,
                            decoration: entry.done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        if (!dense &&
                            entry.body.isNotEmpty &&
                            entry.body != entry.title)
                          Text(
                            entry.body,
                            maxLines: entry.type == EntryType.note ? 6 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ),
                if (time.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(left: 10),
                    constraints: const BoxConstraints(maxWidth: 92),
                    child: Text(
                      time,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall,
                    ),
                  ),
                if (entry.remind != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.notifications_rounded,
                      size: 15,
                      color: p.muted,
                    ),
                  ),
                const SizedBox(width: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class YearView extends StatelessWidget {
  const YearView({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 720 ? 4 : 3;
      final rows = 12 ~/ columns;
      final gap = columns == 4 ? 14.0 : 8.0;
      final pad = columns == 4 ? 24.0 : 12.0;
      final bottom = columns == 4 ? 24.0 : 12.0;
      final height = max(
        128.0,
        (box.maxHeight - bottom - gap * (rows - 1)) / rows,
      );
      return GridView.builder(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, bottom),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisExtent: height,
          crossAxisSpacing: gap,
          mainAxisSpacing: gap,
        ),
        itemCount: 12,
        itemBuilder: (context, i) => _MiniMonth(i + 1),
      );
    },
  );
}

class _MiniMonth extends StatelessWidget {
  const _MiniMonth(this.month);
  final int month;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final counts = [
      for (var d = 1; d <= daysInMonth(plannerYear, month); d++)
        store.on(DateTime.utc(plannerYear, month, d)).length,
    ];
    return Semantics(
      button: true,
      label:
          '${monthNames[month - 1]}, ${counts.fold(0, (a, b) => a + b)} entries',
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            store.showMonth(month);
            store.setView(PlannerView.month);
          },
          child: CustomPaint(
            size: Size.infinite,
            painter: _MiniMonthPainter(
              month,
              counts,
              store.sunday,
              today(),
              p,
              Theme.of(context).textTheme.bodyMedium!,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniMonthPainter extends CustomPainter {
  _MiniMonthPainter(
    this.month,
    this.counts,
    this.sunday,
    this.now,
    this.p,
    this.base,
  );
  final int month;
  final List<int> counts;
  final bool sunday;
  final DateTime now;
  final Palette p;

  /// Carries the platform's font, which a bare TextStyle would not.
  final TextStyle base;

  @override
  void paint(Canvas canvas, Size size) {
    final big = size.width > 170;
    final pad = big ? 14.0 : 8.0;
    final head = big ? 34.0 : 24.0;
    _text(
      canvas,
      shortMonth(month),
      big ? 16 : 13,
      FontWeight.w700,
      now.year == plannerYear && now.month == month ? p.accentText : p.ink,
      Offset(pad + (big ? 3 : 2), pad - 1),
    );
    final cellW = (size.width - pad * 2) / 7;
    final cellH = (size.height - pad * 2 - head) / 6;
    final font = min(cellW * .62, cellH * .66).clamp(7.5, 13.0);
    final grid = monthGrid(month, sunday: sunday);
    for (var i = 0; i < grid.length; i++) {
      final d = grid[i];
      if (d.month != month || d.year != plannerYear) continue;
      final center = Offset(
        pad + cellW * (i % 7 + .5),
        pad + head + cellH * (i ~/ 7 + .5),
      );
      final count = counts[d.day - 1], isToday = d == now;
      if (count > 0 || isToday) {
        final side = min(cellW, cellH) * .94;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: center, width: side, height: side),
            Radius.circular(side * .32),
          ),
          Paint()
            ..color = isToday
                ? p.accent
                : p.accent.withValues(alpha: min(.14 + count * .09, .5)),
        );
      }
      _text(
        canvas,
        '${d.day}',
        font,
        isToday || count > 0 ? FontWeight.w700 : FontWeight.w400,
        isToday ? p.onAccent : p.ink.withValues(alpha: count > 0 ? 1 : .72),
        center,
        centered: true,
      );
    }
  }

  void _text(
    Canvas canvas,
    String s,
    double size,
    FontWeight weight,
    Color color,
    Offset at, {
    bool centered = false,
  }) {
    final t = TextPainter(
      text: TextSpan(
        text: s,
        style: base.copyWith(
          fontSize: size,
          height: 1.2,
          letterSpacing: 0,
          fontWeight: weight,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(canvas, centered ? at - Offset(t.width / 2, t.height / 2) : at);
    t.dispose();
  }

  @override
  bool shouldRepaint(_MiniMonthPainter old) =>
      old.p != p ||
      old.sunday != sunday ||
      old.now != now ||
      old.counts.join() != counts.join();
}

class MonthView extends StatelessWidget {
  const MonthView({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final wide = isWide(context);
    final pager = PeriodPager(
      count: 12,
      index: store.shownMonth - 1,
      onIndex: (i) => store.showMonth(i + 1),
      builder: (_, i) => wide
          ? _MonthBoxes(i + 1)
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: MonthDots(
                month: i + 1,
                selected: store.selected,
                onTap: store.select,
              ),
            ),
    );
    if (!wide) {
      return Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: WeekdayRow(),
          ),
          Flexible(
            flex: 11,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 312),
              child: pager,
            ),
          ),
          Divider(height: 1, color: p.line),
          const Expanded(flex: 9, child: DayList()),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              children: [
                const WeekdayRow(long: true),
                const SizedBox(height: 8),
                Expanded(child: pager),
              ],
            ),
          ),
        ),
        if (MediaQuery.sizeOf(context).width >= 1100) ...[
          VerticalDivider(width: 1, color: p.line),
          const SizedBox(width: 300, child: DayList()),
        ],
      ],
    );
  }
}

/// The selected day beside or below the month.
class DayList extends StatelessWidget {
  const DayList({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final entries = store.on(store.selected);
    return ListView(
      key: ValueKey(store.selected),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      children: [
        Row(
          children: [
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                longDate(store.selected),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            RoundButton(
              Icons.arrow_forward_rounded,
              'Open day',
              () => store.setView(PlannerView.day),
            ),
          ],
        ),
        for (final e in entries) EntryTile(e, key: ValueKey(e.id), dense: true),
      ],
    );
  }
}

/// The roomy month used on wide windows.
class _MonthBoxes extends StatelessWidget {
  const _MonthBoxes(this.month);
  final int month;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final grid = monthGrid(month, sunday: store.sunday);
    final now = today();
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var row = 0; row < grid.length ~/ 7; row++)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: _box(
                        context,
                        store,
                        p,
                        grid[row * 7 + col],
                        now,
                        row,
                        col,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _box(
    BuildContext context,
    PlannerStore store,
    Palette p,
    DateTime d,
    DateTime now,
    int row,
    int col,
  ) {
    final entries = store.on(d);
    final outside = d.month != month;
    final selected = d == store.selected;
    final side = BorderSide(color: p.line, width: .8);
    return Semantics(
      button: true,
      selected: selected,
      label: '${longDate(d)}, ${entries.length} entries',
      child: Material(
        color: selected ? p.tint(p.accent, .12) : Colors.transparent,
        shape: Border(
          top: row == 0 ? BorderSide.none : side,
          left: col == 0 ? BorderSide.none : side,
        ),
        child: InkWell(
          onTap: () => store.select(d),
          onDoubleTap: () => editEntry(context, date: d),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: LayoutBuilder(
              builder: (context, box) {
                const line = 22.0;
                final room = max(0, ((box.maxHeight - 28) / line).floor());
                final shown = entries.length <= room
                    ? entries.length
                    : max(0, room - 1);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 28,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: d == now ? p.accent : null,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          '${d.day}',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: d == now
                                ? p.onAccent
                                : outside
                                ? p.ink.withValues(alpha: .38)
                                : p.ink,
                          ),
                        ),
                      ),
                    ),
                    for (final e in entries.take(shown))
                      SizedBox(
                        height: line,
                        child: _Pill(e, faded: outside),
                      ),
                    if (shown < entries.length && room > 0)
                      SizedBox(
                        height: line,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 6, top: 2),
                          child: Text(
                            '+${entries.length - shown}',
                            textScaler: TextScaler.noScaling,
                            style: Theme.of(context).textTheme.bodySmall!
                                .copyWith(fontSize: 12),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.e, {this.faded = false});
  final Entry e;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: GestureDetector(
        onTap: () => editEntry(context, entry: e),
        child: Container(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: p.tint(p.mark(e.color), faded ? .1 : .22),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            e.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: 12,
              height: 1.2,
              color: e.done || faded ? p.muted : p.ink,
              decoration: e.done ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ),
    );
  }
}

class WeekView extends StatelessWidget {
  const WeekView({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final weeks = plannerWeeks(sunday: store.sunday);
    final index = (daysBetween(weeks.first, store.selected) / 7).floor().clamp(
      0,
      weeks.length - 1,
    );
    return PeriodPager(
      // Changing the first weekday moves every page, so start afresh.
      key: ValueKey(store.sunday),
      count: weeks.length,
      index: index,
      onIndex: (i) => store.select(addDays(store.selected, 7 * (i - index))),
      builder: (context, i) {
        final days = weekOf(weeks[i], sunday: store.sunday);
        return isWide(context) ? _WeekColumns(days) : _WeekRows(days);
      },
    );
  }
}

class _DayBadge extends StatelessWidget {
  const _DayBadge(this.d);
  final DateTime d;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final now = d == today();
    return Semantics(
      button: true,
      label: longDate(d),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => Planner.read(context).select(d, show: PlannerView.day),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 50,
          height: 54,
          decoration: BoxDecoration(
            color: now ? p.accent : null,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                shortWeekday(d.weekday),
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  color: now ? p.onAccent : p.muted,
                ),
              ),
              Text(
                '${d.day}',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 22,
                  height: 1.15,
                  letterSpacing: -.5,
                  fontWeight: FontWeight.w700,
                  color: now ? p.onAccent : p.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeekRows extends StatelessWidget {
  const _WeekRows(this.days);
  final List<DateTime> days;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(10, 0, 16, 88),
      itemCount: 7,
      separatorBuilder: (_, _) => Divider(height: 1, color: p.line),
      itemBuilder: (context, i) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => editEntry(context, date: days[i]),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DayBadge(days[i]),
              const SizedBox(width: 10),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 60),
                  child: Column(
                    children: [
                      for (final e in store.on(days[i]))
                        EntryTile(e, key: ValueKey(e.id), dense: true),
                    ],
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

class _WeekColumns extends StatelessWidget {
  const _WeekColumns(this.days);
  final List<DateTime> days;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final d in days)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  children: [
                    _DayBadge(d),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Material(
                        color: p.card,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => editEntry(context, date: d),
                          child: ListView(
                            padding: const EdgeInsets.all(6),
                            children: [
                              for (final e in store.on(d))
                                _WeekCard(e, key: ValueKey(e.id)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard(this.e, {super.key});
  final Entry e;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: p.tint(p.mark(e.color), .18),
        borderRadius: BorderRadius.circular(11),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => editEntry(context, entry: e),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 7, 4, 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium!.copyWith(
                          fontSize: 14,
                          height: 1.25,
                          color: e.done ? p.muted : p.ink,
                          decoration: e.done
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (e.start != null)
                        Text(
                          clock(e.start!, h24: store.settings.h24),
                          style: text.bodySmall!.copyWith(fontSize: 12),
                        ),
                    ],
                  ),
                ),
                if (e.type == EntryType.task)
                  SizedBox(
                    width: 26,
                    height: 20,
                    child: OverflowBox(
                      minWidth: 0,
                      minHeight: 0,
                      maxWidth: 44,
                      maxHeight: 44,
                      child: Tick(
                        e.done,
                        p.mark(e.color),
                        () => store.putEntry(e.copyWith(done: !e.done)),
                        label: e.title,
                        size: 18,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
