import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/worker_notice.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.icon});

  final String title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Row(
      children: [
        if (icon case final icon?) ...[
          ExcludeSemantics(child: Icon(icon, color: AppColors.primaryBlue)),
          SizedBox(width: ElectroTokens.of(context).gap),
        ],
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
      ],
    ),
  );
}

class StatusChip extends StatelessWidget {
  const StatusChip(
    this.label, {
    super.key,
    required this.tone,
    required this.icon,
  });

  final String label;
  final WorkerNoticeTone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (surface, foreground, accent) = switch (tone) {
      WorkerNoticeTone.critical => (
        AppColors.criticalBg,
        AppColors.errorRed,
        AppColors.errorRed,
      ),
      WorkerNoticeTone.caution => (
        AppColors.warningSurface,
        AppColors.darkNavy,
        AppColors.darkNavy,
      ),
      WorkerNoticeTone.success => (
        Color.alphaBlend(AppColors.greenBg, scheme.surface),
        AppColors.darkNavy,
        AppColors.green,
      ),
      WorkerNoticeTone.neutral => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        scheme.onPrimaryContainer,
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(tokens.chipRadius),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.gap,
          vertical: tokens.gap / 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(icon, size: tokens.spacing, color: accent),
            ),
            SizedBox(width: tokens.gap / 2),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AlertCard extends StatelessWidget {
  const AlertCard({
    super.key,
    required this.title,
    required this.metadata,
    required this.critical,
    this.badge,
    this.onTap,
  });

  final String title;
  final String metadata;
  final bool critical;
  final Widget? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => WorkerNotice(
    icon: critical ? Icons.warning_amber_rounded : Icons.info_outline,
    tone: critical ? WorkerNoticeTone.critical : WorkerNoticeTone.neutral,
    title: title,
    message: metadata,
    badge: badge,
    onTap: onTap,
  );
}

class AreaCard extends StatelessWidget {
  const AreaCard({
    super.key,
    required this.title,
    required this.children,
    this.imageAsset,
  });

  final String title;
  final List<Widget> children;
  final String? imageAsset;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final theme = Theme.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(tokens.cardRadius),
      side: BorderSide(color: theme.colorScheme.outlineVariant),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(shape: shape, shadows: tokens.cardShadow),
      child: Material(
        color: theme.colorScheme.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              fit: StackFit.passthrough,
              children: [
                if (imageAsset case final asset?)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: AppColors.brandLogoBg,
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
                            asset,
                            fit: BoxFit.fitHeight,
                            alignment: Alignment.centerRight,
                            excludeFromSemantics: true,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  AppColors.darkNavy,
                                  AppColors.darkNavy.withValues(alpha: 0.72),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.all(tokens.spacing),
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: imageAsset == null
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.spacing,
                0,
                tokens.spacing,
                tokens.gap,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ShimmerList extends StatelessWidget {
  const ShimmerList({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Actualizando datos',
      liveRegion: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: -1, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 900),
        builder: (context, position, _) => Column(
          children: [
            for (var row = 0; row < 2; row++)
              Container(
                margin: EdgeInsets.only(bottom: tokens.gap),
                height: tokens.sectionGap * 3,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(tokens.cardRadius),
                  gradient: LinearGradient(
                    begin: Alignment(position - 1, 0),
                    end: Alignment(position + 1, 0),
                    colors: [
                      scheme.surfaceContainerHighest,
                      scheme.surface,
                      scheme.surfaceContainerHighest,
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
