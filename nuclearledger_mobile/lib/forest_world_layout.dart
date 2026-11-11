import 'package:flutter/painting.dart';

import 'forest_island_state.dart';

class ForestWorldLayout {
  static const footprints = {
    IslandFacility.berry: Size(440, 300),
    IslandFacility.nest: Size(310, 280),
    IslandFacility.pond: Size(350, 230),
    IslandFacility.mill: Size(280, 320),
    IslandFacility.storehouse: Size(280, 240),
    IslandFacility.observatory: Size(240, 300),
  };
  static const world = Size(4400, 2932);
  static const squirrelRegion = Rect.fromLTWH(120, 1580, 1240, 840);
  static const homeView = Offset(750, 2020);
  static const start = Offset(730, 2070);
  static const plots = {
    IslandFacility.berry: Offset(430, 2040),
    IslandFacility.nest: Offset(850, 2000),
    IslandFacility.pond: Offset(640, 2350),
    IslandFacility.mill: Offset(1160, 2050),
    IslandFacility.storehouse: Offset(1010, 2330),
    IslandFacility.observatory: Offset(300, 2350),
  };
}
