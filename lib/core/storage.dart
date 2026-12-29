import 'dart:io';

import 'backup.dart';

/// Keeps the planner in one file, with the previous save beside it.
///
/// A save is written to a temporary file and renamed into place, so a crash or
/// flat battery mid-save leaves the last good copy.
class Storage {
  Storage(this.dir);
  final Directory dir;

  File get _file => File('${dir.path}/planner.json');
  File get _previous => File('${dir.path}/planner.previous.json');
  Future<void> _queue = Future.value();

  Future<PlannerData> load() async {
    for (final file in [_file, _previous]) {
      if (!await file.exists()) continue;
      try {
        return PlannerData.decode(await file.readAsString());
      } on Exception {
        // Keep the unreadable file for recovery instead of saving over it.
        final stamp = DateTime.now().millisecondsSinceEpoch;
        await file.copy('${file.path}.damaged-$stamp');
      }
    }
    return const PlannerData();
  }

  /// Saves run one at a time, in order.
  Future<void> save(PlannerData data) {
    final result = _queue.then((_) => _write(data.encode()));
    _queue = result.catchError((_) {});
    return result;
  }

  Future<void> _write(String text) async {
    await dir.create(recursive: true);
    final temp = File('${dir.path}/planner.json.tmp');
    await temp.writeAsString(text, flush: true);
    if (await _file.exists()) await _file.copy(_previous.path);
    await temp.rename(_file.path);
  }
}
