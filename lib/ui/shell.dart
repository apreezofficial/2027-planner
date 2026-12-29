import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/days.dart';
import '../core/store.dart';
import 'calendar_views.dart';
import 'day_view.dart';
import 'editor.dart';
import 'goals_habits.dart';
import 'search.dart';
import 'settings.dart';
import 'theme.dart';
import 'widgets.dart';

const _viewNames = {
  PlannerView.year: 'Year',
  PlannerView.month: 'Month',
  PlannerView.week: 'Week',
  PlannerView.day: 'Day',
};
const _icons = {
  PlannerView.year: Icons.grid_view_rounded,
  PlannerView.month: Icons.calendar_month_rounded,
  PlannerView.week: Icons.view_week_rounded,
  PlannerView.day: Icons.view_day_rounded,
  PlannerView.goals: Icons.flag_rounded,
  PlannerView.habits: Icons.repeat_rounded,
};

void _add(BuildContext context) => switch (Planner.read(context).view) {
  PlannerView.goals => editGoal(context),
  PlannerView.habits => editHabit(context),
  _ => editEntry(context),
};

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  /// Desktop shortcuts, ignored while typing or while a panel is open.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return false;
    }
    final keys = HardwareKeyboard.instance;
    final store = Planner.read(context);
    if (event.logicalKey == LogicalKeyboardKey.keyF &&
        (keys.isControlPressed || keys.isMetaPressed)) {
      openSearch(context);
      return true;
    }
    final typing =
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorStateOfType<EditableTextState>() !=
        null;
    if (typing ||
        keys.isControlPressed ||
        keys.isMetaPressed ||
        keys.isAltPressed) {
      return false;
    }
    final views = PlannerView.values;
    final action = <LogicalKeyboardKey, VoidCallback>{
      LogicalKeyboardKey.arrowLeft: () => store.step(-1),
      LogicalKeyboardKey.arrowRight: () => store.step(1),
      LogicalKeyboardKey.keyT: () => store.select(today()),
      LogicalKeyboardKey.keyN: () => _add(context),
      LogicalKeyboardKey.digit1: () => store.setView(views[0]),
      LogicalKeyboardKey.digit2: () => store.setView(views[1]),
      LogicalKeyboardKey.digit3: () => store.setView(views[2]),
      LogicalKeyboardKey.digit4: () => store.setView(views[3]),
      LogicalKeyboardKey.digit5: () => store.setView(views[4]),
      LogicalKeyboardKey.digit6: () => store.setView(views[5]),
    }[event.logicalKey];
    action?.call();
    return action != null;
  }

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final wide = isWide(context);
    final body = Column(
      children: [
        _Header(wide: wide),
        if (store.saveFailed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextButton.icon(
              onPressed: store.save,
              icon: const Icon(Icons.error_outline_rounded),
              label: const Text("Couldn't save. Try again"),
            ),
          ),
        Expanded(
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            child: KeyedSubtree(
              key: ValueKey(store.view),
              child: switch (store.view) {
                PlannerView.year => const YearView(),
                PlannerView.month => const MonthView(),
                PlannerView.week => const WeekView(),
                PlannerView.day => const DayView(),
                PlannerView.goals => const GoalsView(),
                PlannerView.habits => const HabitsView(),
              },
            ),
          ),
        ),
      ],
    );
    final p = Palette.of(context);
    final icons = p.dark ? Brightness.light : Brightness.dark;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: icons,
        statusBarBrightness: p.dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: p.paper,
        systemNavigationBarIconBrightness: icons,
      ),
      child: Scaffold(
        floatingActionButton: wide || store.view == PlannerView.year
            ? null
            : const _AddButton(),
        bottomNavigationBar: wide ? null : const _BottomBar(),
        body: SafeArea(
          bottom: wide,
          child: wide
              ? Row(
                  children: [
                    const _Sidebar(),
                    VerticalDivider(width: 1, color: p.line),
                    Expanded(child: body),
                  ],
                )
              : body,
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return FloatingActionButton(
      onPressed: () => _add(context),
      tooltip: 'Add',
      elevation: 2,
      highlightElevation: 2,
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: const Icon(Icons.add_rounded, size: 28),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final view = store.view;
    final calendar = view.index < 4;
    final d = store.selected;
    final week = weekStart(d, sunday: store.sunday);
    final title = switch (view) {
      PlannerView.year => '$plannerYear',
      PlannerView.month => monthNames[store.shownMonth - 1],
      PlannerView.week => weekTitle(week),
      PlannerView.day => longDate(d),
      PlannerView.goals => 'Goals',
      PlannerView.habits => 'Habits',
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(
        wide ? 24 : 16,
        wide ? 18 : 8,
        wide ? 16 : 6,
        12,
      ),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 4, height: 48),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
              ),
              if (view == PlannerView.week)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    'W${isoWeek(addDays(week, 3))}',
                    style: Theme.of(context).textTheme.labelMedium!
                        .copyWith(color: Palette.of(context).muted),
                  ),
                ),
              if (wide && calendar && view != PlannerView.year) ...[
                RoundButton(
                  Icons.chevron_left_rounded,
                  'Previous',
                  () => store.step(-1),
                ),
                RoundButton(
                  Icons.chevron_right_rounded,
                  'Next',
                  () => store.step(1),
                ),
              ],
              if (calendar)
                RoundButton(
                  Icons.today_rounded,
                  'Today',
                  () => store.select(
                    today(),
                    show: view == PlannerView.year ? PlannerView.day : null,
                  ),
                ),
              if (!wide) ...[
                RoundButton(
                  Icons.search_rounded,
                  'Search',
                  () => openSearch(context),
                ),
                RoundButton(
                  Icons.palette_outlined,
                  'Settings',
                  () => openSettings(context),
                ),
              ],
            ],
          ),
          if (!wide && calendar)
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 10),
              child: Segments(_viewNames, view, store.setView),
            ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar();

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    Widget item(IconData icon, String label, bool on, VoidCallback onTap) =>
        Expanded(
          child: Semantics(
            button: true,
            selected: on,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 56,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 23, color: on ? p.accentText : p.muted),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                        color: on ? p.accentText : p.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    return Material(
      color: p.paper,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.line)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              item(
                Icons.calendar_month_rounded,
                'Planner',
                store.view.index < 4,
                () {
                  if (store.view.index >= 4) {
                    store.setView(PlannerView.values[store.settings.view]);
                  }
                },
              ),
              item(
                Icons.flag_rounded,
                'Goals',
                store.view == PlannerView.goals,
                () => store.setView(PlannerView.goals),
              ),
              item(
                Icons.repeat_rounded,
                'Habits',
                store.view == PlannerView.habits,
                () => store.setView(PlannerView.habits),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar();

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    Widget item(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool on = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? p.tint(p.accent, .18) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: on ? p.accentText : p.muted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      width: 212,
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: IntrinsicHeight(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.icon(
                      onPressed: () => _add(context),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('New'),
                      style: FilledButton.styleFrom(
                        backgroundColor: p.accent,
                        foregroundColor: p.onAccent,
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    for (final v in PlannerView.values) ...[
                      if (v == PlannerView.goals) const SizedBox(height: 14),
                      item(
                        _icons[v]!,
                        _viewNames[v] ??
                            (v == PlannerView.goals ? 'Goals' : 'Habits'),
                        () => store.setView(v),
                        on: store.view == v,
                      ),
                    ],
                    const Spacer(),
                    const SizedBox(height: 16),
                    item(
                      Icons.search_rounded,
                      'Search',
                      () => openSearch(context),
                    ),
                    item(
                      Icons.palette_outlined,
                      'Settings',
                      () => openSettings(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
