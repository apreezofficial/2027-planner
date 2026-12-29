import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/backup.dart';
import '../core/days.dart';
import '../core/models.dart';
import '../core/store.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> openSettings(BuildContext context) =>
    showPanel(context, _SettingsPanel(context));

class _SettingsPanel extends StatefulWidget {
  const _SettingsPanel(this.page);
  final BuildContext page;

  @override
  State<_SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<_SettingsPanel> {
  bool _mixing = false;

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final s = store.settings;
    final preset = accentPresets.indexOf(s.accent);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, isWide(context) ? 20 : 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Segments(
            const {Look.system: 'Auto', Look.light: 'Light', Look.dark: 'Dark'},
            s.look,
            (v) => store.setSettings(s.copyWith(look: v)),
          ),
          _heading('Colour'),
          Swatches(
            [for (final c in accentPresets) Color(c)],
            preset,
            (i) => store.setSettings(s.copyWith(accent: accentPresets[i])),
          ),
          if (_mixing || preset < 0)
            _Mixer(
              Color(s.accent),
              (c) => store.setSettings(s.copyWith(accent: c.toARGB32())),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _mixing = true),
                icon: const Icon(Icons.tune_rounded, size: 20),
                label: const Text('Mix your own'),
              ),
            ),
          _heading('Paper'),
          Swatches(
            [for (final x in papers) p.dark ? x.dark : x.light],
            s.paper,
            (i) => store.setSettings(s.copyWith(paper: i)),
            names: [for (final x in papers) x.name],
          ),
          _heading('Week starts'),
          Segments(
            const {false: 'Monday', true: 'Sunday'},
            s.sundayStart,
            (v) => store.setSettings(s.copyWith(sundayStart: v)),
          ),
          _heading('Clock'),
          Segments(
            const {false: '12-hour', true: '24-hour'},
            s.h24,
            (v) => store.setSettings(s.copyWith(h24: v)),
          ),
          _heading('Backup'),
          Row(
            children: [
              Expanded(
                // The sheet would cover the message that says how it went.
                child: _button(Icons.upload_rounded, 'Export', () {
                  Navigator.pop(context);
                  exportBackup(widget.page);
                }),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _button(Icons.download_rounded, 'Import', () {
                  Navigator.pop(context);
                  importBackup(widget.page);
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(label, style: Theme.of(context).textTheme.labelMedium),
  );

  Widget _button(IconData icon, String label, VoidCallback onTap) {
    final p = Palette.of(context);
    return FilledButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: p.card,
        foregroundColor: p.ink,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class _Mixer extends StatefulWidget {
  const _Mixer(this.color, this.onChanged);
  final Color color;
  final ValueChanged<Color> onChanged;

  @override
  State<_Mixer> createState() => _MixerState();
}

class _MixerState extends State<_Mixer> {
  // Held here so the hue survives passing through grey.
  late var _c = HSLColor.fromColor(widget.color);

  @override
  void didUpdateWidget(_Mixer old) {
    super.didUpdateWidget(old);
    if (widget.color.toARGB32() != _c.toColor().toARGB32()) {
      _c = HSLColor.fromColor(widget.color);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      children: [
        _bar('Hue', _c.hue / 360, (v) => _c.withHue(v * 360), [
          for (var h = 0; h <= 360; h += 30)
            HSLColor.fromAHSL(1, h % 360, .8, .55).toColor(),
        ]),
        _bar('Strength', _c.saturation, _c.withSaturation, [
          _c.withSaturation(0).toColor(),
          _c.withSaturation(1).toColor(),
        ]),
        _bar(
          'Brightness',
          (_c.lightness - .2) / .6,
          (v) => _c.withLightness(.2 + v * .6),
          [
            for (final l in [.2, .5, .8]) _c.withLightness(l).toColor(),
          ],
        ),
      ],
    ),
  );

  Widget _bar(
    String label,
    double value,
    HSLColor Function(double) set,
    List<Color> colors,
  ) {
    void move(double dx, double width) {
      setState(() => _c = set((dx / width).clamp(0.0, 1.0)));
      widget.onChanged(_c.toColor());
    }

    final v = value.clamp(0.0, 1.0);
    void nudge(double by) => move(v + by, 1);
    return Semantics(
      slider: true,
      label: label,
      value: '${(v * 100).round()}%',
      increasedValue: '${((v + .05).clamp(0, 1) * 100).round()}%',
      decreasedValue: '${((v - .05).clamp(0, 1) * 100).round()}%',
      onIncrease: () => nudge(.05),
      onDecrease: () => nudge(-.05),
      child: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => move(d.localPosition.dx, box.maxWidth),
          onHorizontalDragUpdate: (d) => move(d.localPosition.dx, box.maxWidth),
          child: SizedBox(
            height: 42,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 18,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: colors),
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                Positioned(
                  left: v * (box.maxWidth - 28),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: _c.toColor(),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [
                        BoxShadow(color: Color(0x40000000), blurRadius: 5),
                      ],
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

Future<void> exportBackup(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final data = Planner.read(context).data;
  try {
    final saved = await FilePicker.saveFile(
      fileName: 'planner-2027-${keyOf(today())}.json',
      bytes: Uint8List.fromList(utf8.encode(data.encode())),
      mimeType: 'application/json',
    );
    if (saved != null) toastOn(messenger, 'Backup saved');
  } on Exception {
    toastOn(messenger, "Couldn't save the backup");
  }
}

Future<void> importBackup(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final store = Planner.read(context);
  final PlannerData incoming;
  try {
    // Some phones hide .json files behind a filter, so any file can be picked
    // and the contents are checked instead.
    final file = await FilePicker.pickFile();
    if (file == null) return;
    incoming = PlannerData.decode(utf8.decode(await file.readAsBytes()));
  } on FormatException {
    toastOn(messenger, "That isn't a planner backup");
    return;
  } on Exception {
    toastOn(messenger, "Couldn't open that file");
    return;
  }
  if (!context.mounted) return;
  if (store.data.isEmpty) {
    await _restore(messenger, store, incoming, replace: true);
    return;
  }
  final replace = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Import backup'),
      content: Text(
        '${incoming.entries.length} entries, ${incoming.goals.length} goals, '
        '${incoming.habits.length} habits',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Replace all'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Merge'),
        ),
      ],
    ),
  );
  if (replace != null) {
    await _restore(messenger, store, incoming, replace: replace);
  }
}

Future<void> _restore(
  ScaffoldMessengerState messenger,
  PlannerStore store,
  PlannerData incoming, {
  required bool replace,
}) async {
  final before = store.data;
  await store.import(incoming, replace: replace);
  toastOn(
    messenger,
    'Backup restored',
    undo: () => store.import(before, replace: true),
  );
}
