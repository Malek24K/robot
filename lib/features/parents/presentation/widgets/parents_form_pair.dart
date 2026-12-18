import 'package:flutter/material.dart';

/// Keeps form labels readable on small phones and with larger system text.
class ParentsFormPair extends StatelessWidget {
  const ParentsFormPair({
    super.key,
    required this.first,
    required this.second,
    this.breakpoint = 520,
  });
  final Widget first, second;
  final double breakpoint;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      if (bounds.maxWidth < breakpoint ||
          MediaQuery.textScalerOf(context).scale(1) > 1.3) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 16), second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 16),
          Expanded(child: second),
        ],
      );
    },
  );
}
