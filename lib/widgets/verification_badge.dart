import 'package:flutter/material.dart';

class VerificationBadge extends StatelessWidget {
  const VerificationBadge({
    super.key,
    required this.level,
    this.size = 14,
  });

  final int level;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (level <= 0) {
      return const SizedBox.shrink();
    }

    return Icon(
      level >= 2 ? Icons.done_all_rounded : Icons.done_rounded,
      size: size,
      color: Colors.blue,
    );
  }
}

class VerifiedNameText extends StatelessWidget {
  const VerifiedNameText({
    super.key,
    required this.name,
    required this.verificationLevel,
    required this.style,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });

  final String name;
  final int verificationLevel;
  final TextStyle style;
  final int maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Expanded(
          child: Text(
            name,
            style: style,
            maxLines: maxLines,
            overflow: overflow,
          ),
        ),
        if (verificationLevel > 0) ...[
          const SizedBox(width: 4),
          VerificationBadge(level: verificationLevel),
        ],
      ],
    );
  }
}
