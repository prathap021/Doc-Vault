import 'package:flutter/material.dart';

import '../../../../core/constants/supported_formats.dart';

/// Rounded, tinted icon tile identifying a document format.
class FormatBadge extends StatelessWidget {
  const FormatBadge({
    super.key,
    required this.format,
    this.size = 46,
  });

  final DocumentFormat format;
  final double size;

  @override
  Widget build(BuildContext context) {
    return TypeIconTile(
      icon: format.icon,
      color: format.accentColor,
      size: size,
    );
  }
}

class TypeIconTile extends StatelessWidget {
  const TypeIconTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 46,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, color: color, size: size * 0.52),
    );
  }
}
