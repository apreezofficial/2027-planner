import 'package:flutter/material.dart';

import '../core/days.dart';
import '../core/models.dart';
import '../core/store.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> openSearch(BuildContext context) => isWide(context)
    ? showDialog(
        context: context,
        builder: (_) => const Dialog(
          alignment: Alignment(0, -.6),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(width: 560, height: 480, child: _Search()),
        ),
      )
    : Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: SafeArea(child: _Search())),
        ),
      );

class _Search extends StatefulWidget {
  const _Search();
  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = Planner.of(context);
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final hits = store.search(_query);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
          child: Row(
            children: [
              RoundButton(
                Icons.arrow_back_rounded,
                'Back',
                () => Navigator.pop(context),
              ),
              Expanded(
                child: TextField(
                  autofocus: true,
                  style: text.titleMedium!.copyWith(fontSize: 19),
                  decoration: const InputDecoration(hintText: 'Search'),
                  textInputAction: TextInputAction.search,
                  onChanged: (q) => setState(() => _query = q),
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: p.line),
        Expanded(
          child: _query.trim().isNotEmpty && hits.isEmpty
              ? Align(
                  alignment: const Alignment(0, -.7),
                  child: Text('Nothing found', style: text.bodySmall),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemCount: hits.length,
                  itemBuilder: (context, i) => _hit(context, store, hits[i]),
                ),
        ),
      ],
    );
  }

  Widget _hit(BuildContext context, PlannerStore store, SearchHit hit) {
    final p = Palette.of(context);
    final e = hit.entry;
    return ListTile(
      leading: Icon(
        hit.goal != null
            ? Icons.flag_outlined
            : hit.habit != null
            ? Icons.repeat_rounded
            : switch (e!.type) {
                EntryType.task =>
                  e.done
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                EntryType.event => Icons.event_rounded,
                EntryType.note => Icons.notes_rounded,
              },
        color: e == null
            ? p.accentText
            : p.mark(e.color),
      ),
      title: Text(hit.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: e == null
          ? null
          : Text(
              [
                longDate(e.date),
                if (e.start != null) clock(e.start!, h24: store.settings.h24),
              ].join(', '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
      onTap: () {
        Navigator.pop(context);
        if (e != null) {
          store.select(e.date, show: PlannerView.day);
        } else {
          store.setView(
            hit.goal != null ? PlannerView.goals : PlannerView.habits,
          );
        }
      },
    );
  }
}
