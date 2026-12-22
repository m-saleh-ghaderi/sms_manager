import 'package:flutter/material.dart';

import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/custom_rules_controller.dart';
import '../../../../domain/usecases/reclassify_messages_usecase.dart';

/// Opens a preview & confirmation dialog to re-run custom rules and automatic
/// classification across the entire local SQLite message database.
Future<ReclassificationReport?> showReclassifyAllDialog(
  BuildContext context, {
  CustomRulesController? rulesController,
  ReclassifyMessagesUseCase? useCase,
}) {
  return showDialog<ReclassificationReport>(
    context: context,
    builder: (_) => _ReclassifyDialog(
      rulesController:
          rulesController ?? AppDependencies.instance.customRulesController,
      useCase: useCase ?? AppDependencies.instance.reclassifyMessagesUseCase,
    ),
  );
}

class _ReclassifyDialog extends StatefulWidget {
  const _ReclassifyDialog({
    required this.rulesController,
    required this.useCase,
  });

  final CustomRulesController rulesController;
  final ReclassifyMessagesUseCase useCase;

  @override
  State<_ReclassifyDialog> createState() => _ReclassifyDialogState();
}

class _ReclassifyDialogState extends State<_ReclassifyDialog> {
  ReclassificationReport? _preview;
  bool _loadingPreview = true;
  bool _executing = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  Future<void> _loadPreview() async {
    try {
      final report = await widget.useCase.preview(
        customRules: widget.rulesController.rules,
      );
      if (!mounted) return;
      setState(() {
        _preview = report;
        _loadingPreview = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = e.toString();
        _loadingPreview = false;
      });
    }
  }

  Future<void> _executeReclassification() async {
    if (_executing) return;
    setState(() => _executing = true);
    try {
      final report = await widget.useCase.execute(
        customRules: widget.rulesController.rules,
      );
      if (!mounted) return;
      Navigator.of(context).pop(report);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _executing = false;
        _errorText = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final preview = _preview;
    final hasPendingUpdates =
        preview != null && (preview.movedCount > 0 || preview.metadataUpdatedCount > 0);

    return PopScope(
      canPop: !_executing,
      child: AlertDialog(
        title: Text(l10n.reclassifyDialogTitle),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 340,
        child: _loadingPreview
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 8),
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(
                    l10n.reclassifyPreviewLoading,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              )
            : _errorText != null
                ? Text(
                    _errorText!,
                    style: TextStyle(color: theme.colorScheme.error),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SummaryMetricRow(
                        icon: Icons.mark_email_read_outlined,
                        text: l10n.reclassifyTotalScanned(preview!.totalScanned),
                      ),
                      const SizedBox(height: 8),
                      _SummaryMetricRow(
                        icon: Icons.drive_file_move_outline,
                        color: theme.colorScheme.primary,
                        text: l10n.reclassifyMovedCount(preview.movedCount),
                        bold: true,
                      ),
                      const SizedBox(height: 8),
                      _SummaryMetricRow(
                        icon: Icons.rule_rounded,
                        text: l10n.reclassifyCustomRuleMatched(
                          preview.matchedByCustomRuleCount,
                        ),
                      ),
                      if (preview.skippedManualCount > 0) ...[
                        const SizedBox(height: 8),
                        _SummaryMetricRow(
                          icon: Icons.push_pin_outlined,
                          text: l10n.reclassifySkippedManual(
                            preview.skippedManualCount,
                          ),
                        ),
                      ],
                      if (!hasPendingUpdates) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            l10n.reclassifyNoChangesNeeded,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _executing ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        if (!_loadingPreview && _errorText == null)
          FilledButton(
            onPressed:
                (_executing || !hasPendingUpdates) ? null : _executeReclassification,
            child: _executing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.reclassifyExecuteButton),
          ),
      ],
      ),
    );
  }
}

class _SummaryMetricRow extends StatelessWidget {
  const _SummaryMetricRow({
    required this.icon,
    required this.text,
    this.color,
    this.bold = false,
  });

  final IconData icon;
  final String text;
  final Color? color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: color ?? theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
