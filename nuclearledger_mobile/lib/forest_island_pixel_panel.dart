import 'package:flutter/material.dart';

const islandPixelShape = BeveledRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(5)),
  side: BorderSide(color: Color(0xff704324), width: 2),
);

class IslandPixelPanel extends StatelessWidget {
  const IslandPixelPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xffffe3a4),
    shadowColor: const Color(0xff3e2517),
    elevation: 3,
    shape: islandPixelShape,
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}
