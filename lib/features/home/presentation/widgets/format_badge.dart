import 'package:flutter/material.dart';

import '../../../../core/constants/supported_formats.dart';

class FormatBadge extends StatelessWidget {
  const FormatBadge({
    super.key,
    required this.format,
    this.size = 44,
  });

  final DocumentFormat format;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: format.accentColor.withAlpha(28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: format.accentColor.withAlpha(64),
        ),
      ),
      child: Icon(
        format.icon,
        color: format.accentColor,
        size: size * 0.54,
      ),
    );
  }
}
