import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planner2027/core/backup.dart';
import 'package:planner2027/core/models.dart';
import 'package:planner2027/core/storage.dart';
import 'package:planner2027/core/store.dart';
import 'package:planner2027/main.dart';
import 'package:planner2027/ui/theme.dart';

final jan4 = DateTime.utc(2027, 1, 4);

/// Busy enough to show overflow: long names, overlaps and full days.
final busy = PlannerData(
  entries: [
    for (var i = 0; i < 9; i++)
      Entry(
        id: 'e$i',
        type: EntryType.values[i % 3],
        date: jan4,
        title: 'A fairly long title that has to be cut somewhere $i',
        body: 'Some notes',
        start: i < 4 ? null : 540 + i * 20,
        color: i % 6,
        remind: i < 4 ? null : 10,
      ),
  ],
  goals: const [
    Goal(
      id: 'g',
      title: 'Read more books than last year',
      steps: [GoalStep('January book', done: true), GoalStep('February book')],
    ),
    Goal(id: 'm', title: 'Save', month: 2),
  ],
  habits: const [Habit(id: 'h', name: 'Morning run before work', color: 3)],
);

/// Saves nothing: file access never completes inside a widget test.
class NoStorage extends Storage {
  NoStorage() : super(Directory('unused'));
  @override
  Future<void> save(PlannerData data) async {}
}

class FullDisk extends FilePickerPlatform {
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => throw const FileSystemException('Disk full');
}

PlannerStore storeWith(PlannerData data) =>
    PlannerStore(NoStorage(), data, now: jan4);

Future<PlannerStore> open(
  WidgetTester tester,
  Size size, {
  PlannerData? data,
  double text = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final store = storeWith(data ?? const PlannerData());
  await tester.pumpWidget(PlannerApp(store));
  await tester.pumpAndSettle();
  return store;
}

Future<void> done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  const sizes = {
    'small phone': Size(320, 568),
    'phone': Size(390, 844),
    'phone on its side': Size(844, 390),
    'tablet': Size(820, 1180),
    'desktop': Size(1280, 800),
  };
  for (final MapEntry(key: name, value: size) in sizes.entries) {
    for (final text in [1.0, 1.6]) {
      testWidgets('every view fits a $name, text x$text', (tester) async {
        final store = await open(tester, size, data: busy, text: text);
        for (final v in PlannerView.values) {
          store.setView(v);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: v.name);
        }
        await done(tester);
      });
    }
  }

  testWidgets('add, tick, delete and undo a task', (tester) async {
    final store = await open(tester, const Size(390, 844));
    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('title')), 'Buy milk');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.on(jan4).single.title, 'Buy milk');

    await tester.tap(find.bySemanticsLabel('Buy milk').first);
    await tester.pumpAndSettle();
    if (find.byTooltip('Delete').evaluate().isEmpty) {
      expect(store.on(jan4).single.done, isTrue);
      await tester.tap(find.text('Buy milk'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(store.on(jan4), isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.on(jan4).single.title, 'Buy milk');
    await done(tester);
  });

  testWidgets('an open sheet follows a change to dark', (tester) async {
    await open(tester, const Size(390, 844));
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    final sheet = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(sheet.color, papers.first.dark);
    await done(tester);
  });

  testWidgets('the sheet closes so the export result shows', (tester) async {
    FilePickerPlatform.instance = FullDisk();
    await open(tester, const Size(390, 844));
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Export'));
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text("Couldn't save the backup"), findsOneWidget);
    await done(tester);
  });

  testWidgets('swiping changes the month', (tester) async {
    final store = await open(tester, const Size(390, 844));
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
    expect(store.shownMonth, 2);
    expect(find.text('February'), findsOneWidget);
    await done(tester);
  });

  testWidgets('desktop keys work, but not while typing', (tester) async {
    final store = await open(tester, const Size(1280, 800));
    await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
    await tester.pumpAndSettle();
    expect(store.view, PlannerView.day);
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    }
    await tester.pumpAndSettle();
    expect(store.selected, DateTime.utc(2027, 1, 7));

    await tester.tap(find.byKey(const Key('quick-add')).hitTestable());
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pumpAndSettle();
    expect(store.view, PlannerView.day);
    await done(tester);
  });

  test('text stays readable on every paper and accent', () {
    for (final paper in papers) {
      for (final accent in [
        ...accentPresets,
        0xFFFFFF00,
        0xFF000000,
        0xFFFFFFFF,
      ]) {
        for (final dark in [false, true]) {
          final p = Palette(Color(accent), paper, dark);
          final why = '${paper.name} ${accent.toRadixString(16)} dark=$dark';
          expect(contrast(p.ink, p.card), greaterThan(7), reason: why);
          expect(
            contrast(Color.alphaBlend(p.muted, p.card), p.card),
            greaterThan(4.4),
            reason: why,
          );
          expect(
            contrast(p.accentText, p.paper),
            greaterThanOrEqualTo(4.5),
            reason: why,
          );
          expect(
            contrast(p.onAccent, p.accent),
            greaterThanOrEqualTo(3),
            reason: why,
          );
        }
      }
    }
  });
}
