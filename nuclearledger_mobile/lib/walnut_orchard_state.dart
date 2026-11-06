typedef WalnutTree = ({int plot, DateTime planted, int? pickedAt});

class WalnutOrchard {
  const WalnutOrchard({
    this.active = false,
    this.startCount = 0,
    this.startLocal = 0,
    this.startSystem = 0,
    this.trees = const [],
  });

  factory WalnutOrchard.fromJson(Map<String, dynamic> json) => WalnutOrchard(
    active: json['active'] as bool,
    startCount: json['startCount'] as int,
    startLocal: json['startLocal'] as int,
    startSystem: json['startSystem'] as int,
    trees: [
      for (final tree in json['trees'] as List)
        (
          plot: tree['plot'] as int,
          planted: DateTime.parse(tree['planted'] as String),
          pickedAt: tree['pickedAt'] as int?,
        ),
    ],
  );

  final bool active;
  final int startCount;
  final int startLocal;
  final int startSystem;
  final List<WalnutTree> trees;

  int get plotCount {
    var last = -1;
    for (final tree in trees) {
      if (tree.plot > last) last = tree.plot;
    }
    final rows = last < 0 ? 1 : last ~/ 3 + 1;
    return trees.length == rows * 3 ? (rows + 1) * 3 : rows * 3;
  }

  Map<String, Object> toJson() => {
    'active': active,
    'startCount': startCount,
    'startLocal': startLocal,
    'startSystem': startSystem,
    'trees': [
      for (final tree in trees)
        {
          'plot': tree.plot,
          'planted': tree.planted.toIso8601String(),
          'pickedAt': tree.pickedAt,
        },
    ],
  };
}
