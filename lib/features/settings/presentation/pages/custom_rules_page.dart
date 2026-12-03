import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/custom_rules_controller.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../domain/entities/category_info.dart';
import '../../../../domain/entities/custom_rule.dart';
import '../../../../domain/usecases/reclassify_messages_usecase.dart';
import '../widgets/reclassify_dialog.dart';
import '../widgets/rule_editor_sheet.dart';

/// Management screen where users define, reorder, toggle, edit, and delete
/// custom SMS classification rules and trigger full database reclassification.
class CustomRulesPage extends StatefulWidget {
  const CustomRulesPage({
    super.key,
    this.rulesController,
    this.reclassifyUseCase,
  });

  final CustomRulesController? rulesController;
  final ReclassifyMessagesUseCase? reclassifyUseCase;

  @override
  State<CustomRulesPage> createState() => _CustomRulesPageState();
}

class _CustomRulesPageState extends State<CustomRulesPage> {
  late final CustomRulesController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.rulesController ??
        AppDependencies.instance.customRulesController;
  }

  Future<void> _openReclassifyDialog() async {
    final report = await showReclassifyAllDialog(
      context,
      rulesController: _controller,
      useCase: widget.reclassifyUseCase,
    );
    if (!mounted || report == null) return;
    final l10n = context.l10n;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            l10n.reclassifyDoneMessage(
              report.movedCount,
              report.metadataUpdatedCount,
            ),
          ),
        ),
      );
  }

  Future<void> _addRule() async {
    final created = await showRuleEditorSheet(context);
    if (!mounted || created == null) return;
    await _controller.addRule(created);
    if (!mounted) return;
    final l10n = context.l10n;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.ruleSavedAskReclassify),
          action: SnackBarAction(
            label: l10n.reclassifyNowAction,
            onPressed: _openReclassifyDialog,
          ),
        ),
      );
  }

  Future<void> _editRule(CustomRule rule) async {
    final updated = await showRuleEditorSheet(context, existingRule: rule);
    if (!mounted || updated == null) return;
    await _controller.updateRule(updated);
    if (!mounted) return;
    final l10n = context.l10n;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.ruleSavedAskReclassify),
          action: SnackBarAction(
            label: l10n.reclassifyNowAction,
            onPressed: _openReclassifyDialog,
          ),
        ),
      );
  }

  CategoryInfo _categoryFor(String categoryId) {
    return AppConstants.mockCategories.firstWhere(
      (c) => c.id == categoryId,
      orElse: () => AppConstants.mockCategories.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.customRulesTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync_rounded),
            tooltip: l10n.reclassifyTitle,
            onPressed: _openReclassifyDialog,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addRule,
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.addRuleButton),
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final rules = _controller.rules;
          if (rules.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Icon(
                        Icons.rule_folder_outlined,
                        size: 36,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.noCustomRulesTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.noCustomRulesSubtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _addRule,
                      icon: const Icon(Icons.add_rounded),
                      label: Text(l10n.addRuleButton),
                    ),
                  ],
                ),
              ),
            );
          }

          return Column(
            children: [
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.low_priority_rounded,
                          size: 20,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.rulesPriorityHint,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FilledButton.tonalIcon(
                        onPressed: _openReclassifyDialog,
                        icon: const Icon(Icons.sync_rounded, size: 17),
                        label: Text(l10n.reclassifyNowAction),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  buildDefaultDragHandles: false,
                  itemCount: rules.length,
                  onReorderItem: _controller.moveRule,
                  itemBuilder: (context, index) {
                    final rule = rules[index];
                    final cat = _categoryFor(rule.targetCategoryId);
                    final targetName = l10n.categoryName(
                      cat.id,
                      fallbackFa: cat.name,
                    );
                    final summaryParts = <String>[
                      if (rule.senderPattern != null &&
                          rule.senderPattern!.isNotEmpty)
                        l10n.ruleFromSenderSummary(rule.senderPattern!),
                      if (rule.keywords.isNotEmpty)
                        l10n.ruleKeywordsSummary(rule.keywords),
                    ];
                    final titleText = (rule.name?.trim().isNotEmpty == true)
                        ? rule.name!.trim()
                        : targetName;

                    return Card(
                      key: ValueKey(rule.id),
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Opacity(
                        opacity: rule.isEnabled ? 1.0 : 0.55,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _editRule(rule),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                            child: Row(
                              children: [
                                ReorderableDragStartListener(
                                  index: index,
                                  child: Padding(
                                    padding: const EdgeInsets.all(6),
                                    child: Icon(
                                      Icons.drag_indicator_rounded,
                                      color: theme.colorScheme.outline,
                                    ),
                                  ),
                                ),
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor:
                                      cat.color.withValues(alpha: 0.15),
                                  child: Icon(
                                    cat.icon,
                                    color: AppSemanticColors.readableAccent(
                                      cat.color,
                                      theme.brightness,
                                    ),
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              titleText,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (rule.name?.trim().isNotEmpty == true)
                                            Container(
                                              margin: const EdgeInsetsDirectional.only(
                                                start: 6,
                                              ),
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: cat.color
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                targetName,
                                                style: theme.textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: cat.color,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      if (summaryParts.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          summaryParts.join(' • '),
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                      if (rule.applyToContacts) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          l10n.includesContactsBadge,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: rule.isEnabled,
                                  onChanged: (val) =>
                                      _controller.toggleRule(rule.id, val),
                                ),
                                PopupMenuButton<String>(
                                  onSelected: (action) {
                                    if (action == 'edit') {
                                      _editRule(rule);
                                    } else if (action == 'up' && index > 0) {
                                      _controller.reorderRules(
                                        index,
                                        index - 1,
                                      );
                                    } else if (action == 'down' &&
                                        index < rules.length - 1) {
                                      _controller.reorderRules(
                                        index,
                                        index + 1,
                                      );
                                    } else if (action == 'delete') {
                                      _controller.deleteRule(rule.id);
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    if (index > 0)
                                      PopupMenuItem(
                                        value: 'up',
                                        child: Text(l10n.moveUpAction),
                                      ),
                                    if (index < rules.length - 1)
                                      PopupMenuItem(
                                        value: 'down',
                                        child: Text(l10n.moveDownAction),
                                      ),
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Text(l10n.editRuleAction),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text(
                                        l10n.deleteRuleAction,
                                        style: TextStyle(
                                          color: theme.colorScheme.error,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
