import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/bank_colors.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/otp_extractor.dart';
import '../../../../core/widgets/bank_filter_strip.dart';
import '../../../../domain/entities/category_info.dart';
import '../../../../domain/entities/message_entity.dart';

/// Shared list tile displaying a persisted [MessageEntity].
///
/// Supports unread indicator, dual-SIM badge, pin/star state toggles (with
/// accessible touch targets), consistent per-bank branding colors, optional
/// category pills, 1-tap OTP code copy chips, and tap-to-open detail sheet.
class MessageTile extends StatelessWidget {
  const MessageTile({
    super.key,
    required this.message,
    this.onTap,
    this.onToggleStar,
    this.onTogglePin,
    this.isDimmed = false,
    this.statusBadge,
    this.showCategoryBadge = false,
  });

  final MessageEntity message;
  final VoidCallback? onTap;
  final VoidCallback? onToggleStar;
  final VoidCallback? onTogglePin;
  final bool isDimmed;
  final Widget? statusBadge;
  final bool showCategoryBadge;

  static String formatDateTime(DateTime dt, {bool isPersian = true}) {
    final j = JalaliDate.fromDateTime(dt).formatNumeric(persianDigits: isPersian);
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    final formatted = '$j  $hour:$minute';
    return isPersian ? AppLocalizations.fa.digits(formatted) : formatted;
  }

  CategoryInfo _resolveCategory() {
    return AppConstants.mockCategories.firstWhere(
      (c) => c.id == message.primaryCategory,
      orElse: () => AppConstants.mockCategories.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final isDark = theme.brightness == Brightness.dark;
    final isBankSms = message.primaryCategory == 'bank';
    final isOtpSms = message.primaryCategory == 'otp';
    final otpCode = isOtpSms ? extractOtpCode(message.body) : null;

    final resolvedBankName = isBankSms
        ? (message.bankName?.trim().isNotEmpty == true
            ? message.bankName!.trim()
            : message.address.trim())
        : null;
    final bankColor =
        isBankSms ? BankColors.colorFor(resolvedBankName) : null;

    final catInfo = showCategoryBadge ? _resolveCategory() : null;
    final catAccent = catInfo != null
        ? AppSemanticColors.readableAccent(catInfo.color, theme.brightness)
        : null;

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Unread indicator, Sender, SIM Badge, Tabular Time
          Opacity(
            opacity: isDimmed ? 0.65 : 1.0,
            child: Row(
              children: [
                if (!message.isRead) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (message.isPinned) ...[
                  Icon(
                    Icons.push_pin_rounded,
                    size: 15,
                    color: theme.colorScheme.secondary,
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    message.address.isEmpty ? l10n.unknownSender : message.address,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight:
                          message.isRead ? FontWeight.w600 : FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (message.simSlot != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: message.simSlot == 1
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      l10n.simBadge(message.simSlot!),
                      style: AppTextStyles.tabular(
                        theme.textTheme.labelSmall?.copyWith(
                          color: message.simSlot == 1
                              ? theme.colorScheme.onPrimaryContainer
                              : theme.colorScheme.onTertiaryContainer,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  l10n.formatDateTimeNumeric(message.date),
                  style: AppTextStyles.tabular(
                    theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if ((resolvedBankName != null && resolvedBankName.isNotEmpty) ||
              catInfo != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (catInfo != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: catInfo.color.withValues(
                        alpha: isDark ? 0.22 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(catInfo.icon, size: 12, color: catAccent),
                        const SizedBox(width: 4),
                        Text(
                          l10n.categoryName(catInfo.id, fallbackFa: catInfo.name),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: catAccent,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (resolvedBankName != null && resolvedBankName.isNotEmpty)
                  BankNameBadge(bankName: resolvedBankName),
                if (message.cardTail != null)
                  Text(
                    l10n.cardTailLabel(message.cardTail!),
                    style: AppTextStyles.tabular(
                      theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
              ],
            ),
          ],

          if (statusBadge != null) ...[
            const SizedBox(height: 6),
            statusBadge!,
          ],

          const SizedBox(height: 8),

          // Message Body
          Opacity(
            opacity: isDimmed ? 0.62 : 1.0,
            child: Text(
              message.body,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: message.isRead || isDimmed
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.onSurface,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),

          if (otpCode != null || onToggleStar != null || onTogglePin != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                if (otpCode != null)
                  Material(
                    color: theme.colorScheme.primaryContainer.withValues(
                      alpha: isDark ? 0.55 : 0.75,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: otpCode));
                        HapticFeedback.selectionClick();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                l10n.otpCopiedNotice(l10n.digits(otpCode)),
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                      },
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 40),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.copy_rounded,
                              size: 16,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${l10n.copyOtpAction}: ${l10n.digits(otpCode)}',
                              style: AppTextStyles.tabular(
                                theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onPrimaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                if (onTogglePin != null)
                  IconButton(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 44,
                    ),
                    tooltip: message.isPinned
                        ? l10n.unpinMessageTooltip
                        : l10n.pinMessageTooltip,
                    onPressed: onTogglePin,
                    icon: Icon(
                      message.isPinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      size: 19,
                      color: message.isPinned
                          ? theme.colorScheme.secondary
                          : theme.colorScheme.outline,
                    ),
                  ),
                if (onToggleStar != null)
                  IconButton(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 44,
                    ),
                    tooltip: message.isStarred
                        ? l10n.unstarMessageTooltip
                        : l10n.starMessageTooltip,
                    onPressed: onToggleStar,
                    icon: Icon(
                      message.isStarred
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 21,
                      color: message.isStarred
                          ? semantic.star
                          : theme.colorScheme.outline,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    final neutralBorderColor = isDimmed
        ? semantic.cardBorder.withValues(alpha: 0.6)
        : message.isPinned
            ? theme.colorScheme.secondary.withValues(alpha: 0.55)
            : message.isRead
                ? semantic.cardBorder
                : theme.colorScheme.primary.withValues(alpha: 0.45);
    final neutralBorderWidth = isDimmed
        ? 0.8
        : message.isPinned || !message.isRead
            ? 1.25
            : 1.0;

    if (bankColor != null) {
      return BankAccentCard(
        bankColor: bankColor,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        borderRadius: 16,
        elevation: 0,
        borderColor: neutralBorderColor,
        borderWidth: neutralBorderWidth,
        onTap: onTap,
        child: content,
      );
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      elevation: 0,
      color: isDimmed ? theme.colorScheme.surfaceContainer : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: neutralBorderColor,
          width: neutralBorderWidth,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: content,
      ),
    );
  }
}
