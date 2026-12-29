// Draws the app icon and writes it at every size each platform needs.
// Run with: flutter test tool/icons_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

const accent = Color(0xFFFF5A36);

/// A planner page: twelve months, with one marked.
void drawPage(Canvas canvas, double s) {
  final white = Paint()..color = const Color(0xFFFFFFFF);
  const columns = 3, rows = 4;
  final cell = s * .15, gap = s * .05;
  final left = (s - columns * cell - (columns - 1) * gap) / 2;
  final top = (s - rows * cell - (rows - 1) * gap) / 2;
  for (var i = 0; i < 12; i++) {
    final rect = Rect.fromLTWH(
      left + i % columns * (cell + gap),
      top + i ~/ columns * (cell + gap),
      cell,
      cell,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(cell * .3)),
      i == 0 ? white : (Paint()..color = const Color(0x73FFFFFF)),
    );
  }
}

Future<Uint8List> png(
  int size, {
  bool background = true,
  double corner = 0,
  double scale = 1,
}) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final s = size.toDouble();
  if (background) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & Size(s, s),
        Radius.circular(s * corner),
      ),
      Paint()..color = accent,
    );
  }
  canvas.translate(s * (1 - scale) / 2, s * (1 - scale) / 2);
  drawPage(canvas, s * scale);
  final image = await recorder.endRecording().toImage(size, size);
  return (await image.toByteData(format: ImageByteFormat.png))!.buffer
      .asUint8List();
}

/// The same icon as an RGB file: the App Store refuses icons with transparency.
Future<Uint8List> opaquePng(int size) async {
  final codec = await instantiateImageCodec(await png(size));
  final image = (await codec.getNextFrame()).image;
  final rgba = (await image.toByteData())!.buffer.asUint8List();
  final rows = BytesBuilder();
  for (var y = 0; y < size; y++) {
    rows.addByte(0);
    for (var x = 0; x < size; x++) {
      final i = (y * size + x) * 4;
      rows.add([rgba[i], rgba[i + 1], rgba[i + 2]]);
    }
  }
  List<int> u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
  final out = BytesBuilder()..add([137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    out
      ..add(u32(data.length))
      ..add(body)
      ..add(u32(_crc(body)));
  }

  chunk('IHDR', [...u32(size), ...u32(size), 8, 2, 0, 0, 0]);
  chunk('IDAT', zlib.encode(rows.toBytes()));
  chunk('IEND', []);
  return out.toBytes();
}

int _crc(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = c & 1 == 1 ? c >> 1 ^ 0xEDB88320 : c >> 1;
    }
  }
  return c ^ 0xFFFFFFFF;
}

/// A Windows .ico holding PNG images.
Uint8List ico(Map<int, Uint8List> images) {
  final out = BytesBuilder();
  void u16(int v) => out.add([v & 255, v >> 8 & 255]);
  void u32(int v) => out.add([for (var i = 0; i < 4; i++) v >> (8 * i) & 255]);
  u16(0);
  u16(1);
  u16(images.length);
  var offset = 6 + 16 * images.length;
  for (final MapEntry(key: size, value: data) in images.entries) {
    out.add([size % 256, size % 256, 0, 0]);
    u16(1);
    u16(32);
    u32(data.length);
    u32(offset);
    offset += data.length;
  }
  images.values.forEach(out.add);
  return out.toBytes();
}

void main() {
  testWidgets('icons', (tester) async {
    await tester.runAsync(() async {
      final ios = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
      for (final f in ios.listSync().whereType<File>()) {
        final m = RegExp(r'App-([\d.]+)x[\d.]+@(\d)x').firstMatch(f.path);
        if (m == null) continue;
        final size = (double.parse(m[1]!) * int.parse(m[2]!)).round();
        f.writeAsBytesSync(await opaquePng(size));
      }
      const res = 'android/app/src/main/res';
      for (final (name, density) in [
        ('mdpi', 1.0),
        ('hdpi', 1.5),
        ('xhdpi', 2.0),
        ('xxhdpi', 3.0),
        ('xxxhdpi', 4.0),
      ]) {
        File('$res/mipmap-$name/ic_launcher.png')
            .writeAsBytesSync(await png((48 * density).round(), corner: .22));
        File('$res/mipmap-$name/ic_launcher_foreground.png').writeAsBytesSync(
          await png((108 * density).round(), background: false, scale: .68),
        );
      }
      File('windows/runner/resources/app_icon.ico').writeAsBytesSync(
        ico({
          for (final s in [16, 24, 32, 48, 64, 256])
            s: await png(s, corner: .2),
        }),
      );
    });
  });
}
