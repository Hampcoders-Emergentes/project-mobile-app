import 'package:flutter/material.dart';

import 'worker_theme.dart';

enum WorkerNoticeTone { neutral, caution, critical, success }

class WorkerNotice extends StatelessWidget {
  const WorkerNotice({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.tone = WorkerNoticeTone.neutral,
    this.live = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final WorkerNoticeTone tone;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (color, surface, border) = switch (tone) {
      WorkerNoticeTone.neutral => (
        scheme.onSurface,
        scheme.surface,
        scheme.outlineVariant,
      ),
      WorkerNoticeTone.caution => (
        WorkerTheme.caution,
        WorkerTheme.cautionSurface,
        const Color(0xFFFCD34D),
      ),
      WorkerNoticeTone.critical => (
        WorkerTheme.danger,
        WorkerTheme.dangerSurface,
        const Color(0xFFFCA5A5),
      ),
      WorkerNoticeTone.success => (
        WorkerTheme.success,
        WorkerTheme.successSurface,
        const Color(0xFFBBF7D0),
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(icon, color: color)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MergeSemantics(
                    child: Semantics(
                      liveRegion: live,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (message != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              message!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: color,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (action != null) ...[const SizedBox(height: 4), action!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
