import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/days.dart';
import '../core/models.dart';
import '../core/store.dart';
import 'theme.dart';

/// Gives every screen the store and rebuilds it on change.
class Planner extends InheritedNotifier<PlannerStore> {
  const Planner({super.key, required PlannerStore store, required super.child})
    : super(notifier: store);

  static PlannerStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Planner>()!.notifier!;
  static PlannerStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<Planner>()!.notifier!;
}

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 840;

void toast(BuildContext context, String text, {VoidCallback? undo}) =>
    toastOn(ScaffoldMessenger.of(context), text, undo: undo);

void toastOn(
  ScaffoldMessengerState messenger,
  String text, {
  VoidCallback? undo,
}) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(text),
      width: 340,
      persist: false,
      duration: const Duration(seconds: 4),
      action: undo == null
          ? null
          : SnackBarAction(label: 'Undo', onPressed: undo),
    ),
  );

/// A bottom sheet on phones, a dialog on wide windows.
Future<T?> showPanel<T>(BuildContext context, Widget child) {
  if (isWide(context)) {
    return showDialog<T>(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 720),
          child: child,
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        bottom: max(
          MediaQuery.viewInsetsOf(context).bottom,
          MediaQuery.viewPaddingOf(context).bottom,
        ),
      ),
      child: child,
    ),
  );
}

class RoundButton extends StatelessWidget {
  const RoundButton(this.icon, this.label, this.onTap, {super.key});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(icon, size: 22),
    color: Palette.of(context).ink,
    tooltip: label,
    onPressed: onTap,
  );
}

class Segments<T> extends StatelessWidget {
  const Segments(this.options, this.value, this.onChanged, {super.key});
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.ink.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          for (final MapEntry(:key, value: label) in options.entries)
            Expanded(
              child: Semantics(
                button: true,
                selected: key == value,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(key),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: key == value ? p.accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        style: Theme.of(context).textTheme.labelMedium!
                            .copyWith(
                              color: key == value ? p.onAccent : p.muted,
                            ),
                      ),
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

class Swatches extends StatelessWidget {
  const Swatches(
    this.colors,
    this.selected,
    this.onTap, {
    super.key,
    this.names,
  });
  final List<Color> colors;
  final int selected;
  final ValueChanged<int> onTap;
  final List<String>? names;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Wrap(
      spacing: 2,
      runSpacing: 2,
      children: [
        for (var i = 0; i < colors.length; i++)
          Semantics(
            button: true,
            selected: i == selected,
            label: names?[i] ?? 'Colour ${i + 1}',
            child: InkResponse(
              radius: 22,
              onTap: () => onTap(i),
              child: Container(
                width: 42,
                height: 42,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: 2,
                    color: i == selected ? p.ink : Colors.transparent,
                  ),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors[i],
                    shape: BoxShape.circle,
                    border: Border.all(color: p.line),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The tick box used by tasks, habits and goals.
class Tick extends StatelessWidget {
  const Tick(
    this.done,
    this.color,
    this.onTap, {
    super.key,
    this.label,
    this.size = 24,
  });
  final bool done;
  final Color color;
  final VoidCallback? onTap;
  final String? label;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: done,
      enabled: onTap != null,
      label: label,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: done ? color : Colors.transparent,
                borderRadius: BorderRadius.circular(size * .34),
                border: Border.all(color: color, width: 2),
              ),
              child: done
                  ? Icon(
                      Icons.check_rounded,
                      size: size * .72,
                      color: contrast(Colors.white, color) >= 2.6
                          ? Colors.white
                          : const Color(0xFF171A21),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

const reminderChoices = {
  null: 'No reminder',
  0: 'At start',
  10: '10 min before',
  30: '30 min before',
  60: '1 hour before',
  1440: '1 day before',
};

String entryTime(Entry e, bool h24) => [
  if (e.start != null) clock(e.start!, h24: h24),
  if (e.start != null && e.end != null) clock(e.end!, h24: h24),
].join(' – ');

/// Pages through a fixed run of months, weeks or days, in step with [index].
class PeriodPager extends StatefulWidget {
  const PeriodPager({
    super.key,
    required this.count,
    required this.index,
    required this.onIndex,
    required this.builder,
  });
  final int count;
  final int index;
  final ValueChanged<int> onIndex;
  final Widget Function(BuildContext, int) builder;

  @override
  State<PeriodPager> createState() => _PeriodPagerState();
}

class _PeriodPagerState extends State<PeriodPager> {
  late final _pages = PageController(initialPage: widget.index);
  late int _page = widget.index;
  int _moving = 0;

  @override
  void didUpdateWidget(PeriodPager old) {
    super.didUpdateWidget(old);
    if (widget.index == _page) return;
    final near = (widget.index - _page).abs() == 1;
    _page = widget.index;
    // Pages passed on the way must not be reported as the user's choice.
    _moving++;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted && _pages.hasClients) {
        if (near && !MediaQuery.disableAnimationsOf(context)) {
          await _pages.animateToPage(
            _page,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
          );
        } else {
          _pages.jumpToPage(_page);
        }
      }
      _moving--;
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: _pages,
    itemCount: widget.count,
    onPageChanged: (i) {
      if (_moving > 0) return;
      _page = i;
      widget.onIndex(i);
    },
    itemBuilder: widget.builder,
  );
}

class WeekdayRow extends StatelessWidget {
  const WeekdayRow({super.key, this.long = false});
  final bool long;

  @override
  Widget build(BuildContext context) {
    final sunday = Planner.of(context).sunday;
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Text(
                () {
                  final name = shortWeekday((i + (sunday ? 6 : 0)) % 7 + 1);
                  return long ? name : name[0];
                }(),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

/// The compact month used on phones and for picking a date.
class MonthDots extends StatelessWidget {
  const MonthDots({
    super.key,
    required this.month,
    required this.selected,
    required this.onTap,
  });
  final int month;
  final DateTime selected;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final grid = monthGrid(month, sunday: store.sunday);
    final now = today();
    return Column(
      children: [
        for (var row = 0; row < grid.length ~/ 7; row++)
          Expanded(
            child: Row(
              children: [
                for (final d in grid.sublist(row * 7, row * 7 + 7))
                  Expanded(child: _cell(context, store, p, d, now)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(
    BuildContext context,
    PlannerStore store,
    Palette p,
    DateTime d,
    DateTime now,
  ) {
    final entries = store.on(d);
    final isSelected = d == selected;
    final outside = d.year != plannerYear || d.month != month;
    final color = isSelected
        ? p.onAccent
        : d == now
        ? p.accentText
        : outside
        ? p.ink.withValues(alpha: .38)
        : p.ink;
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${longDate(d)}, ${entries.length} entries',
      excludeSemantics: true,
      child: InkResponse(
        onTap: () => onTap(d),
        radius: 26,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isSelected ? p.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${d.day}',
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.3),
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.2,
                    color: color,
                    fontWeight: d == now || isSelected
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final e in entries.take(3))
                      Container(
                        width: 5,
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected
                              ? p.onAccent
                              : p
                                    .mark(e.color)
                                    .withValues(alpha: outside ? .4 : 1),
                        ),
                      ),
                    if (entries.isEmpty) const SizedBox(height: 5),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<DateTime?> pickDay(BuildContext context, DateTime initial) {
  var month = initial.year < plannerYear
      ? 1
      : initial.year > plannerYear
      ? 12
      : initial.month;
  return showDialog<DateTime>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 360,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
          child: StatefulBuilder(
            builder: (context, setState) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    RoundButton(
                      Icons.chevron_left_rounded,
                      'Previous month',
                      month > 1 ? () => setState(() => month--) : null,
                    ),
                    Expanded(
                      child: Text(
                        monthNames[month - 1],
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    RoundButton(
                      Icons.chevron_right_rounded,
                      'Next month',
                      month < 12 ? () => setState(() => month++) : null,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const WeekdayRow(),
                SizedBox(
                  height: 288,
                  child: MonthDots(
                    month: month,
                    selected: initial,
                    onTap: (d) => Navigator.pop(context, d),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
