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
}
