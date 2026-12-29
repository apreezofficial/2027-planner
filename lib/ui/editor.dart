import 'package:flutter/material.dart';

import '../core/days.dart';
import '../core/models.dart';
import '../core/reminders.dart';
import 'theme.dart';
import 'widgets.dart';

void deleteEntry(BuildContext context, Entry e) {
  final store = Planner.read(context);
  store.removeEntry(e.id);
  toast(context, 'Deleted', undo: () => store.putEntry(e));
}

Future<void> editEntry(
  BuildContext context, {
  Entry? entry,
  DateTime? date,
  int? start,
  EntryType type = EntryType.task,
}) => showPanel(
  context,
  _EntryEditor(
    entry: entry,
    date: date ?? Planner.read(context).selected,
    start: start,
    type: type,
    page: context,
  ),
);

class _EntryEditor extends StatefulWidget {
  const _EntryEditor({
    this.entry,
    required this.date,
    this.start,
    required this.type,
    required this.page,
  });
  final Entry? entry;
  final DateTime date;
  final int? start;
  final EntryType type;

  /// The screen underneath, which outlives this panel and shows messages.
  final BuildContext page;

  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor> {
  late final _title = TextEditingController(text: widget.entry?.title);
  late final _body = TextEditingController(text: widget.entry?.body);
  late var _type = widget.entry?.type ?? widget.type;
  late var _date = widget.entry?.date ?? widget.date;
  late int? _start = widget.entry?.start ?? widget.start;
  late int? _end = widget.entry?.end;
  late int? _remind = widget.entry?.remind;
  late var _color = widget.entry?.color ?? 0;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<int?> _pickTime(int initial) async {
    final store = Planner.read(context);
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60 % 24, minute: initial % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(alwaysUse24HourFormat: store.settings.h24),
        child: child!,
      ),
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }

  void _save() {
    final title = _title.text.trim(), body = _body.text.trim();
    if (title.isEmpty && body.isEmpty) {
      Navigator.pop(context);
      return;
    }
    final entry = Entry(
      id: widget.entry?.id ?? newId(),
      type: _type,
      date: _date,
      title: title.isEmpty ? body.split('\n').first : title,
      body: body,
      start: _start,
      end: _start == null ? null : _end,
      color: _color,
      remind: _start == null ? null : _remind,
      done: _type == EntryType.task && (widget.entry?.done ?? false),
    );
    final messenger = ScaffoldMessenger.of(widget.page);
    final store = Planner.read(context)..putEntry(entry);
    Navigator.pop(context);
    if (entry.remind != null) {
      Reminders.instance.allow().then((ok) {
        // Anything scheduled before permission was given may have been dropped.
        if (ok) {
          store.onEntriesChanged?.call();
        } else if (messenger.mounted) {
          toastOn(messenger, 'Turn on notifications to get reminders');
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final h24 = store.settings.h24;
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, isWide(context) ? 20 : 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Segments(
            const {
              EntryType.task: 'Task',
              EntryType.event: 'Event',
              EntryType.note: 'Note',
            },
            _type,
            (t) => setState(() => _type = t),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('title'),
            controller: _title,
            autofocus: widget.entry == null,
            style: text.titleMedium!.copyWith(fontSize: 21),
            decoration: const InputDecoration(hintText: 'Title'),
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
          ),
          TextField(
            controller: _body,
            style: text.bodyLarge,
            decoration: const InputDecoration(
              hintText: 'Notes',
              isDense: true,
              contentPadding: EdgeInsets.only(bottom: 12),
            ),
            minLines: _type == EntryType.note ? 4 : 1,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
          ),
          Divider(height: 1, color: p.line),
          _Row(
            Icons.calendar_today_rounded,
            longDate(_date),
            onTap: () async {
              final d = await pickDay(context, _date);
              if (d != null) setState(() => _date = d);
            },
          ),
          _Row(
            Icons.schedule_rounded,
            _start == null ? 'Any time' : clock(_start!, h24: h24),
            onTap: () async {
              final t = await _pickTime(_start ?? 9 * 60);
              if (t == null) return;
              setState(() {
                final length = _end == null ? null : _end! - _start!;
                _start = t;
                _end = length == null ? null : (t + length).clamp(t + 1, 1440);
              });
            },
            trailing: _start == null
                ? null
                : [
                    TextButton(
                      onPressed: () async {
                        final t = await _pickTime(
                          (_end ?? _start! + 60).clamp(0, 1439),
                        );
                        if (t != null) {
                          setState(() => _end = t > _start! ? t : null);
                        }
                      },
                      child: Text(
                        _end == null
                            ? 'Add end'
                            : 'to ${clock(_end!, h24: h24)}',
                      ),
                    ),
                    RoundButton(
                      Icons.close_rounded,
                      'Remove time',
                      () => setState(() => _start = _end = null),
                    ),
                  ],
          ),
          if (_start != null)
            PopupMenuButton<int>(
              tooltip: '',
              color: p.card,
              // Menus treat null as "dismissed", so -1 stands for none.
              onSelected: (v) => setState(() => _remind = v < 0 ? null : v),
              itemBuilder: (_) => [
                for (final e in reminderChoices.entries)
                  PopupMenuItem(value: e.key ?? -1, child: Text(e.value)),
              ],
              child: _Row(
                _remind == null
                    ? Icons.notifications_none_rounded
                    : Icons.notifications_active_rounded,
                reminderChoices[_remind] ?? '$_remind min before',
              ),
            ),
          const SizedBox(height: 6),
          Swatches(p.marks, _color, (i) => setState(() => _color = i)),
          const SizedBox(height: 14),
          Row(
            children: [
              if (widget.entry != null) ...[
                RoundButton(Icons.delete_outline_rounded, 'Delete', () {
                  Navigator.pop(context);
                  deleteEntry(widget.page, widget.entry!);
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

class SaveButton extends StatelessWidget {
  const SaveButton(this.onTap, {super.key});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      child: const Text('Save'),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.icon, this.label, {this.onTap, this.trailing});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final List<Widget>? trailing;

  @override
  Widget build(BuildContext context) {
    final row = SizedBox(
      height: 50,
      child: Row(
        children: [
          Icon(icon, size: 20, color: Palette.of(context).muted),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          ...?trailing,
        ],
      ),
    );
    return onTap == null
        ? row
        : InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: row,
          );
  }
}
