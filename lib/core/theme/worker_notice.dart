import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'worker_theme.dart';

enum WorkerNoticeTone { neutral, caution, critical, success }

class WorkerNotice extends StatelessWidget {
  const WorkerNotice({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.onTap,
    this.prominent = false,
    this.badge,
    this.tone = WorkerNoticeTone.neutral,
    this.live = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final VoidCallback? onTap;
  final bool prominent;
  final Widget? badge;
  final WorkerNoticeTone tone;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ElectroTokens.of(context);
    final (color, surface, border) = switch (tone) {
      WorkerNoticeTone.neutral => (
        scheme.onSurface,
        scheme.surface,
        scheme.outlineVariant,
      ),
      WorkerNoticeTone.caution => (
        WorkerTheme.caution,
        WorkerTheme.cautionSurface,
        AppColors.warningBorder,
      ),
      WorkerNoticeTone.critical => (
        WorkerTheme.danger,
        WorkerTheme.dangerSurface,
        AppColors.criticalBorder,
      ),
      WorkerNoticeTone.success => (
        WorkerTheme.success,
        WorkerTheme.successSurface,
        AppColors.greenBorder,
      ),
    };

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(tokens.cardRadius),
      side: BorderSide(color: border),
    );
    final content = Padding(
      padding: EdgeInsets.all(prominent ? tokens.sectionGap : tokens.spacing),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(
              icon,
              color: color,
              size: prominent ? tokens.sectionGap + tokens.gap : null,
            ),
          ),
          SizedBox(width: tokens.gap + tokens.gap / 2),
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
                          style:
                              (prominent
                                      ? theme.textTheme.titleLarge
                                      : theme.textTheme.titleMedium)
                                  ?.copyWith(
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
                if (badge != null) ...[SizedBox(height: tokens.gap), badge!],
                if (action != null) ...[const SizedBox(height: 4), action!],
              ],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            ExcludeSemantics(child: Icon(Icons.chevron_right, color: color)),
          ],
        ],
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(shape: shape, shadows: tokens.cardShadow),
      child: Material(
        color: surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? content
            : Semantics(
                button: true,
                child: InkWell(onTap: onTap, child: content),
              ),
      ),
    );
  }
}
