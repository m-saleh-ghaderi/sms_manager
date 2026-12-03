import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../domain/entities/category_info.dart';
import '../../../../domain/entities/custom_rule.dart';

/// Opens a bottom sheet for creating or editing a [CustomRule].
Future<CustomRule?> showRuleEditorSheet(
  BuildContext context, {
  CustomRule? existingRule,
  String? initialSenderPattern,
  String? initialCategoryId,
}) {
  return showModalBottomSheet<CustomRule>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => _RuleEditorSheet(
      existingRule: existingRule,
      initialSenderPattern: initialSenderPattern,
      initialCategoryId: initialCategoryId,
    ),
  );
}

class _RuleEditorSheet extends StatefulWidget {
  const _RuleEditorSheet({
    this.existingRule,
    this.initialSenderPattern,
    this.initialCategoryId,
  });

  final CustomRule? existingRule;
  final String? initialSenderPattern;
  final String? initialCategoryId;

  @override
  State<_RuleEditorSheet> createState() => _RuleEditorSheetState();
}

class _RuleEditorSheetState extends State<_RuleEditorSheet> {
  late CustomRuleMatchMode _matchMode;
  late String _targetCategoryId;
  late bool _applyToContacts;
  late final TextEditingController _nameController;
  late final TextEditingController _senderController;
  late final TextEditingController _keywordsController;

  String? _validationError;

  static final List<CategoryInfo> _folderOptions = AppConstants.mockCategories
      .where((c) => CustomRule.allowedTargetCategories.contains(c.id))
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    final existing = widget.existingRule;
    _matchMode = existing?.matchMode ?? CustomRuleMatchMode.senderOnly;
    _targetCategoryId = _validCategoryOrDefault(
      existing?.targetCategoryId ?? widget.initialCategoryId,
    );
    _applyToContacts = existing?.applyToContacts ?? false;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _senderController = TextEditingController(
      text: existing?.senderPattern ?? widget.initialSenderPattern ?? '',
    );
    _keywordsController = TextEditingController(
      text: existing?.keywords.join('، ') ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _senderController.dispose();
    _keywordsController.dispose();
    super.dispose();
  }

  static String _validCategoryOrDefault(String? candidate) {
    if (candidate != null &&
        CustomRule.allowedTargetCategories.contains(candidate)) {
      return candidate;
    }
    return 'bank';
  }

  bool get _needsSender =>
      _matchMode == CustomRuleMatchMode.senderOnly ||
      _matchMode == CustomRuleMatchMode.senderAndKeyword;

  bool get _needsKeywords =>
      _matchMode == CustomRuleMatchMode.keywordOnly ||
      _matchMode == CustomRuleMatchMode.senderAndKeyword;

  void _submit() {
    final l10n = context.l10n;
    final sender = _senderController.text.trim();
    final keywords = CustomRule.parseKeywords(_keywordsController.text);

    if (_needsSender && sender.isEmpty) {
      setState(() => _validationError = l10n.senderRequiredError);
      return;
    }
    if (_needsKeywords && keywords.isEmpty) {
      setState(() => _validationError = l10n.keywordRequiredError);
      return;
    }

    final existing = widget.existingRule;
    final nameText = _nameController.text.trim();
    final rule = CustomRule(
      id: existing?.id ?? 'rule_${DateTime.now().microsecondsSinceEpoch}',
      name: nameText.isEmpty ? null : nameText,
      matchMode: _matchMode,
      senderPattern: _needsSender ? sender : null,
      keywords: _needsKeywords ? keywords : const [],
      targetCategoryId: _targetCategoryId,
      isEnabled: existing?.isEnabled ?? true,
      applyToContacts: _applyToContacts,
      createdAt: existing?.createdAt ?? DateTime.now(),
    );

    Navigator.of(context).pop(rule);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final parsedKeywords = CustomRule.parseKeywords(_keywordsController.text);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                widget.existingRule == null
                    ? l10n.newRuleTitle
                    : l10n.editRuleTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),

              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Target Folder Picker ──
                      Text(
                        l10n.targetFolderLabel,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _folderOptions.map((cat) {
                          final selected = _targetCategoryId == cat.id;
                          return ChoiceChip(
                            avatar: Icon(
                              cat.icon,
                              size: 16,
                              color: selected
                                  ? theme.colorScheme.onPrimaryContainer
                                  : AppSemanticColors.readableAccent(
                                      cat.color,
                                      theme.brightness,
                                    ),
                            ),
                            label: Text(
                              l10n.categoryName(cat.id, fallbackFa: cat.name),
                            ),
                            selected: selected,
                            onSelected: (_) =>
                                setState(() => _targetCategoryId = cat.id),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),

                      // ── Match Mode Selector ──
                      Text(
                        l10n.matchConditionLabel,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<CustomRuleMatchMode>(
                        segments: [
                          ButtonSegment(
                            value: CustomRuleMatchMode.senderOnly,
                            label: Text(
                              l10n.ruleMatchModeLabel(
                                CustomRuleMatchMode.senderOnly,
                              ),
                            ),
                            icon: const Icon(
                              Icons.alternate_email_rounded,
                              size: 16,
                            ),
                          ),
                          ButtonSegment(
                            value: CustomRuleMatchMode.keywordOnly,
                            label: Text(
                              l10n.ruleMatchModeLabel(
                                CustomRuleMatchMode.keywordOnly,
                              ),
                            ),
                            icon: const Icon(Icons.text_fields_rounded, size: 16),
                          ),
                          ButtonSegment(
                            value: CustomRuleMatchMode.senderAndKeyword,
                            label: Text(
                              l10n.ruleMatchModeLabel(
                                CustomRuleMatchMode.senderAndKeyword,
                              ),
                            ),
                            icon: const Icon(Icons.join_inner_rounded, size: 16),
                          ),
                        ],
                        selected: {_matchMode},
                        onSelectionChanged: (selection) {
                          setState(() {
                            _matchMode = selection.first;
                            _validationError = null;
                          });
                        },
                      ),
                      const SizedBox(height: 14),

                      // ── Sender Input ──
                      if (_needsSender) ...[
                        TextField(
                          controller: _senderController,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: l10n.senderPatternLabel,
                            hintText: l10n.senderPatternHint,
                            border: const OutlineInputBorder(),
                            prefixIcon: const Icon(Icons.tag_rounded),
                          ),
                          onChanged: (_) {
                            if (_validationError != null) {
                              setState(() => _validationError = null);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                      ],

                      // ── Keywords Input + Live Chips ──
                      if (_needsKeywords) ...[
                        TextField(
                          controller: _keywordsController,
                          decoration: InputDecoration(
                            labelText: l10n.keywordsLabel,
                            hintText: l10n.keywordsHint,
                            border: const OutlineInputBorder(),
                            prefixIcon: const Icon(Icons.key_rounded),
                          ),
                          onChanged: (_) =>
                              setState(() => _validationError = null),
                        ),
                        if (parsedKeywords.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: parsedKeywords
                                .map(
                                  (kw) => Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(kw),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 12),
                      ],

                      // ── Optional Rule Name ──
                      TextField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          labelText: l10n.ruleNameOptionalLabel,
                          hintText: l10n.ruleNameOptionalHint,
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.label_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 6),

                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.applyToContactsLabel),
                        subtitle: Text(l10n.applyToContactsSubtitle),
                        value: _applyToContacts,
                        onChanged: (v) => setState(() => _applyToContacts = v),
                      ),
                    ],
                  ),
                ),
              ),

              if (_validationError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _validationError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 10),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.cancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _submit,
                      icon: const Icon(Icons.check_rounded),
                      label: Text(l10n.saveRuleButton),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
