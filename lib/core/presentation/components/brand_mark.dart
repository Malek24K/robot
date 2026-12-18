import 'package:flutter/material.dart';

import 'package:vimo/core/assets.dart';

class VimoBrandMark extends StatelessWidget {
  const VimoBrandMark({super.key, this.size = 34});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    AppAssets.brandMark,
    width: size,
    height: size,
    filterQuality: FilterQuality.high,
    excludeFromSemantics: true,
  );
}
