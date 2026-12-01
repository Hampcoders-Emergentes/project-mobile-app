import 'package:flutter/material.dart';

import '../theme/worker_theme.dart';

class LoadingButton extends StatelessWidget {
  const LoadingButton({
    super.key,
    required this.label,
    required this.enabled,
    required this.loading,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 350);
    final active = enabled || loading;
    final foreground = active ? colors.onPrimary : colors.onSurfaceVariant;

    return Center(
      child: Semantics(
        liveRegion: loading,
        label: loading ? 'Comprobando acceso…' : null,
        child: AnimatedContainer(
          width: loading
              ? WorkerTheme.controlSize
              : WorkerTheme.loadingButtonWidth,
          height: WorkerTheme.controlSize,
          duration: duration,
          curve: Curves.easeInOutCubic,
          decoration: BoxDecoration(
            color: active ? colors.primary : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(
              loading
                  ? WorkerTheme.controlSize / 2
                  : WorkerTheme.loadingButtonRadius,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: foreground,
              disabledForegroundColor: foreground,
              padding: EdgeInsets.zero,
              textStyle: theme.textTheme.labelLarge,
            ),
            onPressed: enabled && !loading ? onPressed : null,
            child: AnimatedSwitcher(
              duration: duration,
              child: loading
                  ? SizedBox.square(
                      key: const ValueKey(true),
                      dimension: 24,
                      child: reducedMotion
                          ? Icon(Icons.hourglass_top_rounded, color: foreground)
                          : CircularProgressIndicator(
                              color: foreground,
                              strokeWidth: 2.5,
                            ),
                    )
                  : Text(
                      label,
                      key: const ValueKey(false),
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
