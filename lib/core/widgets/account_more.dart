import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'worker_visuals.dart';

const accountMoreDestination = NavigationDestination(
  icon: Icon(Icons.more_horiz),
  label: 'Más',
);

/// Provides access to the authenticated account from routes in the role's navigator.
class AccountMoreScope extends InheritedWidget {
  const AccountMoreScope({super.key, required this.open, required super.child});

  final VoidCallback open;

  static VoidCallback? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AccountMoreScope>()?.open;

  @override
  bool updateShouldNotify(AccountMoreScope oldWidget) => open != oldWidget.open;
}

/// Access to Más from detail screens that don't have a section tab bar.
class AccountMoreBar extends StatelessWidget {
  const AccountMoreBar._({required this.open, this.previous});

  final VoidCallback? open;
  final Widget? previous;

  static Widget? maybeOf(
    BuildContext context, {
    bool enabled = true,
    Widget? previous,
  }) {
    final open = AccountMoreScope.maybeOf(context);
    return open == null
        ? previous
        : AccountMoreBar._(open: enabled ? open : null, previous: previous);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?previous,
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spacing,
              0,
              tokens.spacing,
              tokens.gap,
            ),
            child: Align(
              heightFactor: 1,
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  foregroundColor: AppColors.primaryBlue,
                  backgroundColor: AppColors.drawerBg,
                  minimumSize: const Size(48, 48),
                ),
                onPressed: open == null
                    ? null
                    : () {
                        if (ModalRoute.of(context)?.isCurrent != false) open!();
                      },
                icon: accountMoreDestination.icon,
                label: const Text('Más'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class AccountMoreScreen extends StatelessWidget {
  const AccountMoreScreen({
    super.key,
    required this.subtitle,
    required this.content,
    this.navigation,
  });

  final String? subtitle;
  final Widget content;
  final Widget? navigation;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.appBarBg,
        foregroundColor: AppColors.darkNavy,
        toolbarHeight: 28 + MediaQuery.textScalerOf(context).scale(44),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Más'),
            if (subtitle case final store?)
              Text(
                store,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
          ],
        ),
      ),
      bottomNavigationBar: navigation,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                tokens.spacing,
                tokens.spacing,
                tokens.spacing,
                tokens.spacing + 80,
              ),
              children: [content],
            ),
          ),
        ),
      ),
    );
  }
}

class AccountMoreSection extends StatelessWidget {
  const AccountMoreSection({
    super.key,
    required this.account,
    required this.onSignOut,
    this.activity = const [],
  });

  final List<AccountMoreRow> account;
  final List<AccountMoreRow> activity;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Mi cuenta'),
        SizedBox(height: tokens.gap),
        _AccountCard(rows: account),
        if (activity.isNotEmpty) ...[
          SizedBox(height: tokens.sectionGap),
          const SectionHeader('Actividad'),
          SizedBox(height: tokens.gap),
          _AccountCard(rows: activity),
        ],
        SizedBox(height: tokens.spacing),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.errorRed,
            backgroundColor: AppColors.surface,
            side: BorderSide(color: AppColors.criticalBorder),
            minimumSize: const Size(48, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.chipRadius),
            ),
          ),
          onPressed: () {
            HapticFeedback.lightImpact();
            onSignOut();
          },
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Cerrar sesión'),
        ),
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.rows});

  final List<AccountMoreRow> rows;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: AppColors.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: const BorderSide(color: AppColors.lightGray),
      ),
      child: Column(
        children: [
          for (final (index, row) in rows.indexed) ...[
            if (index != 0)
              Divider(
                height: 1,
                indent: tokens.spacing,
                endIndent: tokens.spacing,
                color: AppColors.lightGray,
              ),
            row,
          ],
        ],
      ),
    );
  }
}

class AccountMoreRow extends StatelessWidget {
  const AccountMoreRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return ListTile(
      leading: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.all(tokens.gap),
          decoration: BoxDecoration(
            color: AppColors.drawerBg,
            borderRadius: BorderRadius.circular(tokens.chipRadius),
          ),
          child: Icon(icon, color: AppColors.primaryBlue),
        ),
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppColors.darkNavy,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: AppColors.idText),
      ),
      trailing: onTap == null
          ? null
          : const ExcludeSemantics(child: Icon(Icons.chevron_right)),
      onTap: onTap,
    );
  }
}
