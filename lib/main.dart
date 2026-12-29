import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'core/days.dart';
import 'core/models.dart';
import 'core/reminders.dart';
import 'core/storage.dart';
import 'core/store.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = Storage(await getApplicationSupportDirectory());
  final store = PlannerStore(storage, await storage.load());
  runApp(PlannerApp(store));

  void sync() =>
      Reminders.instance.sync(() => store.entries, h24: store.settings.h24);
  await Reminders.instance.start(
    (day) => store.select(parseKey(day), show: PlannerView.day),
  );
  store.onEntriesChanged = sync;
  sync();
}

class PlannerApp extends StatefulWidget {
  const PlannerApp(this.store, {super.key});
  final PlannerStore store;

  @override
  State<PlannerApp> createState() => _PlannerAppState();
}

class _PlannerAppState extends State<PlannerApp> {
  late final AppLifecycleListener _life;
  DateTime _day = today();

  // Themes are costly to build and every change to the store lands here.
  (int, int)? _themeKey;
  late ThemeData _light, _dark;

  void _updateThemes(Settings s) {
    final key = (s.accent, s.paper);
    if (key == _themeKey) return;
    _themeKey = key;
    final accent = Color(s.accent);
    final paper = papers[s.paper.clamp(0, papers.length - 1)];
    _light = plannerTheme(Palette(accent, paper, false));
    _dark = plannerTheme(Palette(accent, paper, true));
  }

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onHide: widget.store.save,
      onExitRequested: () async {
        await widget.store.save();
        return AppExitResponse.exit;
      },
      onResume: () {
        // Left open overnight: follow today, and refill the reminder queue.
        final now = today();
        if (now != _day && widget.store.selected == clampDay(_day)) {
          widget.store.select(now);
        }
        _day = now;
        widget.store.onEntriesChanged?.call();
      },
    );
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Planner(
    store: widget.store,
    child: Builder(
      builder: (context) {
        final s = Planner.of(context).settings;
        _updateThemes(s);
        return MaterialApp(
          title: '2027 Planner',
          debugShowCheckedModeBanner: false,
          theme: _light,
          darkTheme: _dark,
          themeMode: switch (s.look) {
            Look.system => ThemeMode.system,
            Look.light => ThemeMode.light,
            Look.dark => ThemeMode.dark,
          },
          home: const Shell(),
        );
      },
    ),
  );
}
