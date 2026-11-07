library;

import 'package:flutter/material.dart';

import '../theme.dart';

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 26, 28, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: context.seal.textPrimary,
                    fontSize: SealType.titleLarge,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: context.seal.textSecondary,
                      fontSize: SealType.body,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class PartialResultBanner extends StatelessWidget {
  const PartialResultBanner({
    super.key,
    required this.message,
    this.warning = false,
  });

  final String message;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final color = warning ? context.seal.warning : context.seal.accentBright;
    return Container(
      margin: const EdgeInsets.fromLTRB(28, 4, 28, 8),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        border: Border.all(color: color.withValues(alpha: .22)),
        borderRadius: BorderRadius.circular(SealRadius.card),
      ),
      child: Row(
        children: [
          Icon(
            warning ? Icons.cloud_off_outlined : Icons.info_outline,
            size: 18,
            color: color,
          ),
          const SizedBox(width: SealSpace.sm),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: SealType.label),
            ),
          ),
        ],
      ),
    );
  }
}
