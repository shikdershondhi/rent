import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../domain/fee_ledger.dart';
import 'status_pill.dart';

class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.name, {this.status, super.key});

  final String name;
  final MonthStatus? status;

  @override
  Widget build(BuildContext context) {
    final words = name.trim().split(RegExp(r'\s+'));
    final initials = [
      if (words.first.isNotEmpty) words.first.characters.first,
      if (words.length > 1) words.last.characters.first,
    ].join().toUpperCase();
    final color =
        status?.colorFor(Theme.of(context).colorScheme) ??
        AppTheme.primaryIndigo;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: 21,
        backgroundColor: color.withValues(alpha: 0.14),
        foregroundColor: Color.lerp(
          color,
          dark ? Colors.white : Colors.black,
          0.4,
        ),
        child: FittedBox(
          child: Text(
            initials,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}
