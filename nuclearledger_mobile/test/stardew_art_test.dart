import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/stardew_art.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('原版图集可解码，地面及耕地取样不落到透明区域', () async {
    final outdoors = await StardewArt.load('outdoors');
    expect(outdoors.width, 400);
    expect(outdoors.height, 1264);
    final pixels = (await outdoors.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!;
    expect(pixels.getUint8(((184 * outdoors.width + 8) * 4) + 3), 255);
    expect(pixels.getUint8(((120 * outdoors.width + 24) * 4) + 3), 255);
    final soil = await StardewArt.load('soil');
    final soilPixels = (await soil.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!;
    expect(soilPixels.getUint8(((24 * soil.width + 40) * 4) + 3), 255);
    for (final sheet in [
      'oak',
      'pine',
      'houses',
      'mill',
      'shed',
      'fence',
      'crops',
    ]) {
      final image = await StardewArt.load(sheet);
      expect(image.width, greaterThan(0), reason: sheet);
      expect(image.height, greaterThan(0), reason: sheet);
    }
    expect((await StardewArt.load('houses')).height, greaterThanOrEqualTo(432));
  });

  test('耕地四边接续不透明，中心与圆角分别使用原版对应图块', () async {
    final soil = await StardewArt.load('soil');
    final pixels = (await soil.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    int alpha(ui.Rect source, int localX, int localY) => pixels.getUint8(
      (((source.top.toInt() + localY) * soil.width +
                  source.left.toInt() +
                  localX) *
              4) +
          3,
    );
    for (var row = 0; row < 3; row++) {
      for (var column = 0; column < 4; column++) {
        final source = StardewArt.soilTile(column, row, 4, 3);
        expect(alpha(source, 8, 8), 255);
        if (column < 3) expect(alpha(source, 15, 8), 255);
        if (column > 0) expect(alpha(source, 0, 8), 255);
        if (row < 2) expect(alpha(source, 8, 15), 255);
        if (row > 0) expect(alpha(source, 8, 0), 255);
      }
    }
    expect(alpha(StardewArt.soilTile(0, 0, 4, 3), 0, 0), 0);
    expect(alpha(StardewArt.soilTile(3, 2, 4, 3), 15, 15), 0);
  });
}
