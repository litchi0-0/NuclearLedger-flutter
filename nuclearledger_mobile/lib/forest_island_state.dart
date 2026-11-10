import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum IslandFacility {
  berry('浆果花园', '采一篮甜甜的浆果', 60, 1, 20),
  nest('树洞小屋', '有一个安心打盹的家', 90, 2, 20),
  pond('林间池塘', '在水边钓鱼、看涟漪', 150, 3, 20),
  mill('林间风车', '让风车磨出香喷喷的谷粉', 260, 4, 12),
  storehouse('橡果仓库', '把捡来的橡果收进木箱', 520, 6, 16),
  observatory('星光瞭望塔', '登上石塔看夜空', 1000, 9, 20);

  const IslandFacility(
    this.label,
    this.description,
    this.baseCost,
    this.bonus,
    this.maxLevel,
  );
  final String label;
  final String description;
  final int baseCost;
  final int bonus;
  final int maxLevel;
}

enum IslandBuildingStage {
  foundation('待建', 0, 1),
  starter('初建', 1, 1),
  expanded('扩建', 5, 1.09),
  master('精工', 10, 1.18);

  const IslandBuildingStage(this.label, this.minLevel, this.scale);
  final String label;
  final int minLevel;
  final double scale;

  static IslandBuildingStage atLevel(int level) =>
      values.lastWhere((stage) => level >= stage.minLevel);
}

class ForestIsland {
  const ForestIsland({
    required this.units,
    required this.updatedAt,
    this.levels = const [],
  });

  factory ForestIsland.fresh(DateTime now) =>
      ForestIsland(units: 120 * 60000, updatedAt: now);

  factory ForestIsland.fromJson(Map<String, dynamic> json) {
    final levels = (json['levels'] as List).cast<int>();
    final units = json['units'] as int;
    if ((levels.length != 3 && levels.length != IslandFacility.values.length) ||
        levels.asMap().entries.any(
          (entry) =>
              entry.value < 0 ||
              entry.value > IslandFacility.values[entry.key].maxLevel,
        ) ||
        units < 0) {
      throw const FormatException('小岛存档格式无效');
    }
    return ForestIsland(
      units: units,
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      levels: List.unmodifiable(levels),
    );
  }

  final int units;
  final DateTime updatedAt;
  final List<int> levels;
  int get coins => units ~/ 60000;
  int level(IslandFacility facility) =>
      facility.index < levels.length ? levels[facility.index] : 0;
  IslandBuildingStage stage(IslandFacility facility) =>
      IslandBuildingStage.atLevel(level(facility));
  int get rate =>
      1 +
      IslandFacility.values.fold<int>(
        0,
        (total, facility) => total + level(facility) * facility.bonus,
      );
  int cost(IslandFacility facility) =>
      facility.baseCost * (level(facility) + 1) * (level(facility) + 1);

  ForestIsland settle(DateTime now) {
    if (!now.isAfter(updatedAt)) return this;
    final elapsed = now.difference(updatedAt).inMilliseconds.clamp(0, 28800000);
    return ForestIsland(
      units: units + elapsed * rate,
      updatedAt: now,
      levels: levels,
    );
  }

  ForestIsland? buy(IslandFacility facility, DateTime now) {
    final settled = settle(now);
    if (level(facility) >= facility.maxLevel ||
        settled.coins < cost(facility)) {
      return null;
    }
    final next = IslandFacility.values.map(level).toList();
    next[facility.index]++;
    return ForestIsland(
      units: settled.units - cost(facility) * 60000,
      updatedAt: settled.updatedAt,
      levels: List.unmodifiable(next),
    );
  }

  Map<String, Object> toJson() => {
    'units': units,
    'updatedAt': updatedAt.toIso8601String(),
    'levels': IslandFacility.values.map(level).toList(),
  };
}

class ForestIslandStore extends ChangeNotifier {
  ForestIslandStore(this.prefs, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;

  static const storageKey = 'forest.island.v1';
  final SharedPreferencesAsync prefs;
  final DateTime Function() clock;
  ForestIsland? island;
  bool busy = false;
  bool _disposed = false;
  int welcomeCoins = 0;

  Future<void> load() async {
    if (busy) return;
    busy = true;
    try {
      final raw = await prefs.getString(storageKey);
      final saved = raw == null
          ? ForestIsland.fresh(clock())
          : ForestIsland.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final next = saved.settle(clock());
      await prefs.setString(storageKey, jsonEncode(next.toJson()));
      welcomeCoins = next.coins - saved.coins;
      island = next;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> buy(IslandFacility facility) =>
      _save((current) => current.buy(facility, clock()));

  Future<bool> checkpoint() => _save((current) => current.settle(clock()));

  Future<bool> _save(ForestIsland? Function(ForestIsland) change) async {
    if (busy || island == null || _disposed) return false;
    busy = true;
    notifyListeners();
    try {
      final next = change(island!);
      if (next == null) return false;
      await prefs.setString(storageKey, jsonEncode(next.toJson()));
      island = next;
      return true;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
