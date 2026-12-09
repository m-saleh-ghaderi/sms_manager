import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/bank_colors.dart';
import '../../../../core/widgets/bank_filter_strip.dart';
import '../../../../domain/classifier/discount_offer_extractor.dart';

/// Brand-focused card displaying an active [DiscountOffer] with highlighted
/// discount value, remaining validity badge, 1-tap promo code copy button,
/// and direct link launcher when a purchase URL is present.
class DiscountOfferCard extends StatelessWidget {
  const DiscountOfferCard({
    super.key,
    required this.offer,
    required this.now,
    this.onTap,
    this.onOpenUrl,
  });

  final DiscountOffer offer;
  final DateTime now;
  final VoidCallback? onTap;
  final ValueChanged<String>? onOpenUrl;

  IconData _topicIcon(DiscountTopic topic) {
    return switch (topic) {
      DiscountTopic.food => Icons.restaurant_rounded,
      DiscountTopic.transport => Icons.directions_car_rounded,
      DiscountTopic.insurance => Icons.verified_user_rounded,
      DiscountTopic.shopping => Icons.shopping_bag_rounded,
      DiscountTopic.digital => Icons.school_rounded,
      DiscountTopic.other => Icons.local_offer_rounded,
    };
  }

  String _expiryText(AppLocalizations l10n) {
    final expiresAt = offer.expiry.expiresAt;
    if (expiresAt == null) {
      return l10n.discountRecent30DaysLabel;
    }

    final today = DateTime(now.year, now.month, now.day);
    final expDay = DateTime(expiresAt.year, expiresAt.month, expiresAt.day);
    final dayDiff = expDay.difference(today).inDays;
    final hoursLeft = expiresAt.difference(now).inHours;

    if (dayDiff <= 0) {
      if (hoursLeft > 0 && hoursLeft <= 12) {
        return l10n.discountExpiresInHours(hoursLeft);
      }
      return l10n.discountExpiresToday;
    }
    if (dayDiff == 1) {
      return l10n.discountExpiresTomorrow;
    }
    if (dayDiff <= 7) {
      return l10n.discountExpiresInDays(dayDiff);
    }
    return l10n.discountValidBadge(offer.expiry.jalaliExpiry);
  }

  Future<void> _copyCode(BuildContext context, String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.discountCodeCopied(code)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final isDark = theme.brightness == Brightness.dark;

    final brandColor = BankColors.colorFor(offer.brandName);
    final brandAccent = BankColors.readableAccent(brandColor, theme.brightness);
    final expiryColor = offer.expiry.expiresAt == null
        ? theme.colorScheme.onSurfaceVariant
        : offer.isExpiringSoon
            ? semantic.warning
            : semantic.credit;

    return BankAccentCard(
      bankColor: brandColor,
      borderRadius: 16,
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Brand Avatar + Store Name + Topic Tag + Highlighted Value Badge
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: brandColor.withValues(alpha: isDark ? 0.22 : 0.13),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: brandColor.withValues(alpha: 0.30),
                      width: 0.8,
                    ),
                  ),
                  child: Icon(
                    _topicIcon(offer.topic),
                    size: 20,
                    color: brandAccent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            offer.brandName,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: semantic.subtleSurface,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              l10n.discountTopicLabel(offer.topic),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (offer.message.simSlot != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: semantic.subtleSurface,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                l10n.simBadge(offer.message.simSlot!),
                                style: AppTextStyles.tabular(
                                  theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10.5,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        l10n.formatDateTimeNumeric(offer.message.date),
                        style: AppTextStyles.tabular(
                          theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.outline,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (offer.discountValueLabel != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: brandColor.withValues(alpha: isDark ? 0.24 : 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: brandColor.withValues(alpha: 0.40),
                        width: 0.9,
                      ),
                    ),
                    child: Text(
                      offer.discountValueLabel!,
                      style: AppTextStyles.tabular(
                        theme.textTheme.labelMedium?.copyWith(
                          color: brandAccent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 9),

            // Concise SMS Offer Summary
            Text(
              offer.summaryText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),

            // Status Pill + 1-Tap Copy Promo Code + Open Link Action
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: expiryColor.withValues(alpha: isDark ? 0.18 : 0.11),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        offer.isExpiringSoon
                            ? Icons.timer_outlined
                            : Icons.check_circle_outline_rounded,
                        size: 14,
                        color: expiryColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _expiryText(l10n),
                        style: AppTextStyles.tabular(
                          theme.textTheme.labelSmall?.copyWith(
                            color: expiryColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (offer.hasPromoCode)
                  Material(
                    color: theme.colorScheme.primaryContainer.withValues(
                      alpha: isDark ? 0.48 : 0.72,
                    ),
                    borderRadius: BorderRadius.circular(9),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _copyCode(context, offer.promoCode!),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 34),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.copy_rounded,
                                size: 15,
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                l10n.discountCopyCodeLabel(offer.promoCode!),
                                style: AppTextStyles.tabular(
                                  theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (offer.hasActionUrl && onOpenUrl != null)
                  Material(
                    color: semantic.subtleSurface,
                    borderRadius: BorderRadius.circular(9),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onOpenUrl!(offer.actionUrl!),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 34),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: semantic.cardBorder,
                            width: 0.9,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.open_in_new_rounded,
                              size: 14,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              l10n.discountOpenLinkLabel,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
