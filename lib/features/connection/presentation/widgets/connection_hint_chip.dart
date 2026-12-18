import 'package:flutter/material.dart';
import 'package:vimo/core/theme/app_theme.dart';

class ConnectionHintChip extends StatelessWidget {
  const ConnectionHintChip(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: p.surface.withValues(alpha: .65),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: p.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: p.primaryBright, size: 16),
          const SizedBox(width: 7),
          Text(
            text,
            style: TextStyle(
              color: p.ink,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
