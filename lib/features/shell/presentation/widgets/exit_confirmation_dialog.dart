import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';

/// Prompts the user to confirm before exiting the application.
///
/// Returns `true` if the user explicitly confirms exiting, or `false` if the
/// dialog is dismissed or declined.
Future<bool> showExitConfirmationDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (dialogContext) => const _ExitConfirmationDialog(),
  );
  return result == true;
}

class _ExitConfirmationDialog extends StatelessWidget {
  const _ExitConfirmationDialog();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return AlertDialog(
      icon: Center(
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.exit_to_app_rounded,
            color: theme.colorScheme.primary,
            size: 24,
          ),
        ),
      ),
      title: Text(
        l10n.exitConfirmTitle,
        textAlign: TextAlign.center,
      ),
      content: Text(
        l10n.exitConfirmMessage,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.5,
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      actions: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.exitConfirmNo),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l10n.exitConfirmYes),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
