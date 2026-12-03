import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/custom_rules_controller.dart';
import '../../../../core/utils/phone_normalizer.dart';
import '../../../../domain/classifier/message_classifier.dart';
import '../../../../domain/entities/category_info.dart';
import '../../../../domain/entities/custom_rule.dart';
import '../../../../domain/entities/message_entity.dart';
import '../../../../domain/repositories/message_repository.dart';
import '../../../../domain/usecases/reclassify_messages_usecase.dart';
import '../../../settings/presentation/widgets/reclassify_dialog.dart';
import '../../../settings/presentation/widgets/rule_editor_sheet.dart';

/// Opens a draggable bottom sheet displaying full SMS details and user actions.
Future<void> showMessageDetailSheet({
  required BuildContext context,
  required MessageEntity message,
  required IMessageRepository repository,
  Widget? statusBadge,
  CustomRulesController? customRulesController,
  ReclassifyMessagesUseCase? reclassifyUseCase,
}) {
  if (!message.isRead) {
    repository.markAsRead(message.smsId);
  }

  var isStarred = message.isStarred;
  var isPinned = message.isPinned;
  var currentCategory = message.primaryCategory;
  var isManualOverride = message.userOverride;
  String? pinErrorMessage;
  String? inlineNotice;
  bool offerReclassify = false;

  CategoryInfo resolveCategoryInfo(String id) {
    return AppConstants.mockCategories.firstWhere(
      (c) => c.id == id,
      orElse: () => AppConstants.mockCategories.first,
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final theme = Theme.of(ctx);
        final l10n = ctx.l10n;
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.3,
          maxChildSize: 0.85,
          expand: false,
          builder: (_, scrollController) => Padding(
            padding: const EdgeInsets.all(20),
            child: ListView(
              controller: scrollController,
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
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        l10n.senderLabel(message.address),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (message.simSlot != null)
                      Chip(
                        label: Text(l10n.simCard(message.simSlot!)),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.receivedAtLabel(message.date),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (statusBadge != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: statusBadge,
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: Icon(
                        isStarred
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: 18,
                        color: isStarred ? Colors.amber.shade700 : null,
                      ),
                      label: Text(
                        isStarred ? l10n.starredLabel : l10n.starActionLabel,
                      ),
                      onPressed: () async {
                        final next = !isStarred;
                        await repository.toggleStarred(message.smsId, next);
                        if (!ctx.mounted) return;
                        setSheetState(() => isStarred = next);
                      },
                    ),
                    ActionChip(
                      avatar: Icon(
                        isPinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        size: 18,
                        color: isPinned ? theme.colorScheme.secondary : null,
                      ),
                      label: Text(
                        isPinned ? l10n.pinnedLabel : l10n.pinActionLabel,
                      ),
                      onPressed: () async {
                        final next = !isPinned;
                        final allowed = await repository.togglePinned(
                          message.smsId,
                          next,
                        );
                        if (!ctx.mounted) return;
                        if (allowed) {
                          setSheetState(() {
                            isPinned = next;
                            pinErrorMessage = null;
                          });
                        } else {
                          setSheetState(() {
                            pinErrorMessage = l10n.pinLimitReached;
                          });
                        }
                      },
                    ),
                    ActionChip(
                      avatar: Icon(
                        resolveCategoryInfo(currentCategory).icon,
                        size: 18,
                        color: resolveCategoryInfo(currentCategory).color,
                      ),
                      label: Text(
                        isManualOverride
                            ? '${l10n.categoryName(currentCategory, fallbackFa: resolveCategoryInfo(currentCategory).name)} (${l10n.manualOverrideBadge})'
                            : l10n.moveFolderAction,
                      ),
                      onPressed: () async {
                        final selected = await showModalBottomSheet<String>(
                          context: ctx,
                          useRootNavigator: true,
                          isScrollControlled: true,
                          builder: (pickerCtx) {
                            final pickerL10n = pickerCtx.l10n;
                            final pickerTheme = Theme.of(pickerCtx);
                            final folders = AppConstants.mockCategories
                                .where(
                                  (c) => CustomRule.allowedTargetCategories
                                      .contains(c.id),
                                )
                                .toList();

                            return SafeArea(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                                child: SingleChildScrollView(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        pickerL10n.chooseFolderForMessageTitle,
                                        style: pickerTheme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      if (isManualOverride)
                                        ListTile(
                                          leading: const Icon(
                                            Icons.auto_fix_high_rounded,
                                          ),
                                          title: Text(
                                            pickerL10n.resetAutoCategoryAction,
                                          ),
                                          onTap: () => Navigator.of(pickerCtx)
                                              .pop('__reset_auto__'),
                                        ),
                                      ...folders.map((cat) {
                                        final isSelected =
                                            cat.id == currentCategory;
                                        return ListTile(
                                          leading: Icon(
                                            cat.icon,
                                            color: cat.color,
                                          ),
                                          title: Text(
                                            pickerL10n.categoryName(
                                              cat.id,
                                              fallbackFa: cat.name,
                                            ),
                                          ),
                                          trailing: isSelected
                                              ? Icon(
                                                  Icons.check_circle_rounded,
                                                  color: pickerTheme
                                                      .colorScheme.primary,
                                                )
                                              : null,
                                          onTap: () => Navigator.of(pickerCtx)
                                              .pop(cat.id),
                                        );
                                      }),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        );

                        if (!ctx.mounted || selected == null) return;

                        if (selected == '__reset_auto__') {
                          final rules = customRulesController?.rules ??
                              AppDependencies.instance.customRulesController.rules;
                          final result = const MessageClassifier().classify(
                            body: message.body,
                            senderAddress: message.address,
                            customRules: rules,
                            isContact: message.senderType == SenderType.contact,
                            normalizedSenderAddress: message.normalizedAddress,
                          );
                          await repository.updateCategory(
                            message.smsId,
                            result.categoryId,
                            userOverride: false,
                          );
                          if (!ctx.mounted) return;
                          setSheetState(() {
                            currentCategory = result.categoryId;
                            isManualOverride = false;
                            inlineNotice = ctx.l10n.messageMovedToFolderNotice(
                              ctx.l10n.categoryName(
                                result.categoryId,
                                fallbackFa: resolveCategoryInfo(result.categoryId).name,
                              ),
                            );
                            offerReclassify = false;
                          });
                        } else if (selected != currentCategory ||
                            !isManualOverride) {
                          await repository.updateCategory(
                            message.smsId,
                            selected,
                            userOverride: true,
                          );
                          if (!ctx.mounted) return;
                          final movedCat = resolveCategoryInfo(selected);
                          setSheetState(() {
                            currentCategory = selected;
                            isManualOverride = true;
                            inlineNotice = ctx.l10n.messageMovedToFolderNotice(
                              ctx.l10n.categoryName(
                                movedCat.id,
                                fallbackFa: movedCat.name,
                              ),
                            );
                            offerReclassify = false;
                          });
                        }
                      },
                    ),
                    if (message.address.trim().isNotEmpty)
                      ActionChip(
                        avatar: const Icon(Icons.rule_rounded, size: 18),
                        label: Text(l10n.createRuleFromSenderAction),
                        onPressed: () async {
                          final initialFolder = (currentCategory != 'contacts' &&
                                  currentCategory != 'unknown')
                              ? currentCategory
                              : null;
                          final created = await showRuleEditorSheet(
                            ctx,
                            initialSenderPattern: message.address,
                            initialCategoryId: initialFolder,
                          );
                          if (created == null) return;

                          final rulesCtrl = customRulesController ??
                              AppDependencies.instance.customRulesController;
                          await rulesCtrl.addRule(created, insertAtTop: true);
                          if (!ctx.mounted) return;
                          setSheetState(() {
                            inlineNotice = ctx.l10n.ruleSavedAskReclassify;
                            offerReclassify = true;
                          });
                        },
                      ),
                  ],
                ),
                if (inlineNotice != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer
                          .withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            inlineNotice!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onPrimaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (offerReclassify)
                          TextButton(
                            onPressed: () async {
                              final rulesCtrl = customRulesController ??
                                  AppDependencies.instance.customRulesController;
                              final report = await showReclassifyAllDialog(
                                ctx,
                                rulesController: rulesCtrl,
                                useCase: reclassifyUseCase,
                              );
                              if (!ctx.mounted || report == null) return;
                              setSheetState(() {
                                inlineNotice = ctx.l10n.reclassifyDoneMessage(
                                  report.movedCount,
                                  report.metadataUpdatedCount,
                                );
                                offerReclassify = false;
                              });
                            },
                            child: Text(l10n.reclassifyNowAction),
                          ),
                      ],
                    ),
                  ),
                ],
                if (pinErrorMessage != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer
                          .withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            pinErrorMessage!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onErrorContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 24),
                SelectableText(
                  message.body,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
