import 'package:flutter/material.dart';
import 'package:vimo/core/theme/app_theme.dart';

class PairingInstruction extends StatelessWidget {
  const PairingInstruction(this.number, this.title, this.body);
  final int number;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return Padding(
      padding: const EdgeInsets.only(bottom: 17),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$number',
              style: TextStyle(
                color: p.primaryBright,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  body,
                  style: TextStyle(color: p.muted, height: 1.75, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
