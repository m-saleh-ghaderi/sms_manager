import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../../domain/classifier/discount_offer_extractor.dart';
import '../../domain/entities/custom_rule.dart';
import '../../domain/entities/financial_insights.dart';
import '../security/biometric_lock_controller.dart';
import '../utils/currency_formatter.dart';
import '../utils/digit_formatter.dart';
import '../utils/jalali_date.dart';
import 'locale_controller.dart';

/// Bilingual localization strings and formatters for SMS Manager (`fa` & `en`).
///
/// Always preserves the Iranian Shamsi (Jalali) calendar in both languages:
/// - In Persian (`fa`): Persian labels, Persian month names, and Persian digits (`۰-۹`).
/// - In English (`en`): English labels, transliterated Shamsi month names, and ASCII digits (`0-9`).
class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const AppLocalizations fa = AppLocalizations(Locale('fa'));
  static const AppLocalizations en = AppLocalizations(Locale('en'));

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = [
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  /// Safely resolves [AppLocalizations] from [context].
  ///
  /// Falls back to default Persian ([fa]) if [AppLocalizations.delegate] is
  /// absent (e.g. isolated widget tests wrapped in a minimal `MaterialApp`
  /// where Flutter's test runner defaults platform locale to `en_US`).
  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ?? fa;
  }

  bool get isPersian => locale.languageCode != 'en';

  String _pick(String persianText, String englishText) =>
      isPersian ? persianText : englishText;

  /// Converts numbers inside UI text to Persian digits when [isPersian] is true.
  String digits(Object value) =>
      localizeDigits(value.toString(), isPersian: isPersian);

  // ── General / Formatting ──

  String get appName => _pick('مدیریت پیامک', 'SMS Manager');

  String formatJalali(JalaliDate date) =>
      date.formatNumeric(persianDigits: isPersian);

  String formatDateTimeNumeric(DateTime dt) {
    final j = JalaliDate.fromDateTime(dt).formatNumeric(persianDigits: isPersian);
    final hh = digits(dt.hour.toString().padLeft(2, '0'));
    final mm = digits(dt.minute.toString().padLeft(2, '0'));
    return '$j  $hh:$mm';
  }

  String formatDateTimeCompact(DateTime dt) {
    final j = JalaliDate.fromDateTime(dt).formatNumeric(persianDigits: isPersian);
    final hh = digits(dt.hour.toString().padLeft(2, '0'));
    final mm = digits(dt.minute.toString().padLeft(2, '0'));
    return '$j • $hh:$mm';
  }

  String formatTimeOnly(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return digits('$hh:$mm');
  }

  String formatMonthDay(JalaliDate date) {
    final month = date.localizedMonthName(isPersian: isPersian);
    return digits('${date.day} $month ${date.year}');
  }

  String formatCurrency(
    int amountRial,
    CurrencyUnit unit, {
    bool includeUnit = true,
  }) =>
      CurrencyFormatter.format(
        amountRial,
        unit,
        includeUnit: includeUnit,
        isPersian: isPersian,
      );

  String formatCompactCurrency(int amountRial, CurrencyUnit unit) =>
      CurrencyFormatter.formatCompact(amountRial, unit, isPersian: isPersian);

  String currencyUnitLabel(CurrencyUnit unit) =>
      CurrencyFormatter.unitLabel(unit, isPersian: isPersian);

  // ── Navigation / Shell ──

  String get navHome => _pick('خانه', 'Home');
  String get navInsights => _pick('تراکنش‌ها', 'Insights');
  String get navDiscounts => _pick('تخفیفات', 'Discounts');
  String get navSettings => _pick('تنظیمات', 'Settings');
  String get exitConfirmTitle => _pick('خروج از برنامه', 'Exit App');
  String get exitConfirmMessage => _pick(
        'آیا مطمئن هستید که می‌خواهید از برنامه خارج شوید؟',
        'Are you sure you want to exit the app?',
      );
  String get exitConfirmNo => _pick('خیر', 'No');
  String get exitConfirmYes => _pick('بله، خروج', 'Yes, Exit');

  // ── Splash Screen ──

  String get splashInitStatus => _pick(
        'در حال راه‌اندازی و بررسی مجوزها...',
        'Initializing and checking permissions...',
      );
  String get splashCheckingPermissions =>
      _pick('در حال بررسی دسترسی‌ها...', 'Checking permissions...');
  String get splashSubtitle => _pick(
        'مدیریت و دسته‌بندی هوشمند و آفلاین پیامک‌ها',
        'Smart offline SMS organization & categorization',
      );
  String get splashPermPermanentlyDenied => _pick(
        'دسترسی پیامک یا مخاطبین غیرفعال است.\nلطفاً از تنظیمات برنامه آن را فعال کنید.',
        'SMS or Contacts permission is disabled.\nPlease enable it in app settings.',
      );
  String get splashPermDenied => _pick(
        'برای خواندن و دسته‌بندی پیامک‌ها، نیاز به تایید دسترسی است.',
        'Permission is required to read and categorize SMS messages.',
      );
  String get openAppSettings =>
      _pick('باز کردن تنظیمات برنامه', 'Open App Settings');
  String get retryGrantPermissions =>
      _pick('تلاش مجدد و تایید دسترسی', 'Retry & Grant Access');
  String get offlinePrivacyGuarantee => _pick(
        '۱۰۰٪ آفلاین و محافظت از حریم خصوصی',
        '100% Offline & Privacy Protected',
      );

  // ── Categories ──

  static const Map<String, String> _categoryNamesEn = {
    'contacts': 'Contacts',
    'unknown': 'Unknown',
    'bank': 'Banking',
    'otp': 'Verification Codes',
    'promo': 'Promotional',
    'discount': 'Discounts',
    'order': 'Orders & Delivery',
    'bill': 'Bills',
    'travel': 'Travel & Booking',
    'government': 'Gov Services',
    'operator': 'Telecom',
    'suspicious': 'Suspicious',
    'recent': 'Recent Messages',
    'starred': 'Starred',
  };

  static const Map<String, String> _categoryNamesFa = {
    'contacts': 'مخاطبین',
    'unknown': 'ناشناس',
    'bank': 'بانکی',
    'otp': 'کد تأیید',
    'promo': 'تبلیغاتی',
    'discount': 'تخفیف‌ها',
    'order': 'سفارش و مرسوله',
    'bill': 'قبوض',
    'travel': 'سفر و رزرو',
    'government': 'خدمات دولتی',
    'operator': 'اپراتور',
    'suspicious': 'مشکوک',
    'recent': 'آخرین پیام‌ها',
    'starred': 'نشان‌دار',
  };

  String categoryName(String id, {String? fallbackFa}) {
    if (isPersian) {
      return _categoryNamesFa[id] ?? fallbackFa ?? 'دسته $id';
    }
    return _categoryNamesEn[id] ?? 'Folder $id';
  }

  // ── Home ──

  String get homeSearchHint => _pick(
        'جستجوی پیام‌ها، شماره یا کلمات کلیدی...',
        'Search messages, numbers, or keywords...',
      );
  String get filtersTooltip => _pick('فیلترها', 'Filters');
  String get simFilterTooltip => _pick('فیلتر سیم‌کارت', 'SIM Filter');
  String get allSims => _pick('هر دو سیم‌کارت', 'Both SIMs');
  String simCard(int slot) =>
      isPersian ? digits('سیم‌کارت $slot') : 'SIM $slot';
  String simBadge(int slot) => isPersian ? digits('سیم $slot') : 'SIM $slot';
  String showingSim(int slot) =>
      isPersian ? digits('نمایش سیم‌کارت $slot') : 'Showing SIM $slot';
  String get syncMessagesTooltip => _pick('همگام‌سازی پیام‌ها', 'Sync Messages');

  String messageCountLabel(int count) {
    if (isPersian) return digits('$count پیام');
    return count == 1 ? '1 message' : '$count messages';
  }

  // ── Inbox & Shared Message List / Tile / Detail Sheet ──

  String get rawInboxTitle =>
      _pick('صندوق پیام‌های دریافتی', 'Incoming Messages Inbox');
  String get rawInboxEmptySubtitle => _pick(
        'صندوق پیام‌های ورودی دستگاه خالی است.',
        'Your device SMS inbox is empty.',
      );
  String get syncNewMessagesTooltip =>
      _pick('همگام‌سازی پیام‌های جدید', 'Sync New Messages');
  String syncErrorBanner(String error) => _pick(
        'خطا در همگام‌سازی با گوشی (نمایش پیام‌های ذخیره‌شده): $error',
        'Device sync error (showing cached messages): $error',
      );
  String get retry => _pick('تلاش مجدد', 'Retry');

  String get searchMessagesHint => _pick(
        'جستجو در پیام‌ها یا شماره فرستنده...',
        'Search message body or sender...',
      );
  String get clearTooltip => _pick('پاک کردن', 'Clear');
  String get allMessagesChip => _pick('همه پیام‌ها', 'All Messages');
  String get loadingLocalDb => _pick(
        'در حال بارگذاری از دیتابیس محلی...',
        'Loading from local database...',
      );
  String get dbReadErrorTitle => _pick(
        'خطا در خواندن دیتابیس محلی',
        'Error reading local database',
      );
  String get noMessagesFoundTitle =>
      _pick('هیچ پیامی یافت نشد', 'No messages found');
  String get noMessagesDefaultSubtitle =>
      _pick('در این بخش پیامی ثبت نشده است.', 'No messages saved in this section.');
  String get noSearchResultsSubtitle => _pick(
        'نتیجه‌ای برای جستجوی شما پیدا نشد.',
        'No results matched your search.',
      );
  String get unknownSender => _pick('نامشخص', 'Unknown');
  String senderLabel(String address) => _pick(
        'فرستنده: ${address.isEmpty ? unknownSender : address}',
        'From: ${address.isEmpty ? unknownSender : address}',
      );
  String receivedAtLabel(DateTime dt) => _pick(
        'تاریخ دریافت: ${formatDateTimeNumeric(dt)}',
        'Received: ${formatDateTimeNumeric(dt)}',
      );

  String get pinMessageTooltip => _pick('پین کردن پیام', 'Pin message');
  String get unpinMessageTooltip => _pick('برداشتن پین', 'Unpin');
  String get starMessageTooltip => _pick('نشان‌دار کردن', 'Star');
  String get unstarMessageTooltip => _pick('حذف نشان', 'Remove star');
  String get pinnedLabel => _pick('پین شده', 'Pinned');
  String get pinActionLabel => _pick('پین کردن', 'Pin');
  String get starredLabel => _pick('نشان‌دار شده', 'Starred');
  String get starActionLabel => _pick('نشان‌دار کردن', 'Star');

  String get pinLimitReached => _pick(
        'حداکثر ۲ پیام قابل پین کردن است',
        'Maximum 2 pinned items per folder',
      );

  String cardTailLabel(String tail) =>
      isPersian ? digits('کارت $tail') : 'Card ${digits(tail)}';

  // ── Category & Discounts ──

  String noBankMessagesFound(String localizedBank) => _pick(
        'پیامی از $localizedBank یافت نشد',
        'No messages found from $localizedBank',
      );

  String get discountActiveEmptyTitle =>
      _pick('تخفیف فعالی پیدا نشد', 'No active discounts found');
  String get discountActiveEmptySubtitle => _pick(
        'همه تخفیف‌های دارای تاریخ انقضا منقضی شده‌اند.',
        'All discount offers with an expiry date have expired.',
      );
  String get discountExpiredEmptyTitle =>
      _pick('تخفیف منقضی‌شده‌ای نیست', 'No expired discounts');
  String get discountExpiredEmptySubtitle => _pick(
        'هیچ تخفیف تاریخ‌گذشته‌ای در این بخش ثبت نشده است.',
        'No expired discount messages are recorded here.',
      );

  String categoryEmptyTitle(String catDisplayName) => _pick(
        'پیامی در «$catDisplayName» نیست',
        'No messages in "$catDisplayName"',
      );

  String categoryEmptySubtitle(String id) {
    if (!isPersian) {
      return switch (id) {
        'starred' => 'You have not starred any messages yet.',
        'contacts' => 'No messages from contacts recorded yet.',
        'unknown' => 'No unknown sender messages recorded yet.',
        _ => 'No messages have been saved in this category yet.',
      };
    }
    return switch (id) {
      'starred' => 'هنوز پیامی را نشان‌دار نکرده‌اید.',
      'contacts' => 'هنوز پیامی از مخاطبین در دیتابیس ثبت نشده است.',
      'unknown' => 'هیچ پیام ناشناسی در دیتابیس ثبت نشده است.',
      _ => 'هنوز پیامی در این دسته‌بندی ثبت نشده است.',
    };
  }

  String discountFilterAll(int count) =>
      _pick('همه (${digits(count)})', 'All ($count)');
  String discountFilterActive(int count) =>
      _pick('فعال (${digits(count)})', 'Active ($count)');
  String discountFilterExpired(int count) =>
      _pick('منقضی شده (${digits(count)})', 'Expired ($count)');

  String discountExpiredBadge(JalaliDate? jalali) {
    if (jalali == null) return _pick('منقضی شده', 'Expired');
    final dateText = formatJalali(jalali);
    return _pick('منقضی شده • $dateText', 'Expired • $dateText');
  }

  String discountValidBadge(JalaliDate? jalali) {
    if (jalali == null) return _pick('فعال', 'Active');
    final dateText = formatJalali(jalali);
    return _pick('معتبر تا $dateText', 'Valid until $dateText');
  }

  String get discountDebugTooltip =>
      _pick('پیامک‌های تخفیف آزمایشی', 'Demo Discount SMS');
  String get discountDebugSeed => _pick(
        'تولید ۱۰ پیامک تخفیف نمونه',
        'Generate 10 Sample Discount SMS',
      );
  String get discountDebugClear => _pick(
        'حذف پیامک‌های آزمایشی تخفیف',
        'Clear Demo Discount SMS',
      );
  String discountDebugSeeded(int count) => _pick(
        '${digits(count)} پیامک تخفیف آزمایشی اضافه شد',
        'Added $count demo discount messages',
      );
  String discountDebugCleared(int deleted) => _pick(
        '${digits(deleted)} پیامک تخفیف آزمایشی حذف شد',
        'Removed $deleted demo discount messages',
      );

  // ── Active Discounts Tab ──

  String get discountsTabTitle => _pick('تخفیفات فعال', 'Active Discounts');
  String discountsActiveCountSubtitle(int count) => _pick(
        '${digits(count)} تخفیف فعال در پیامک‌ها',
        '$count active discounts available',
      );
  String get discountsSearchHint => _pick(
        'جستجو در نام فروشگاه، کد یا موضوع تخفیف...',
        'Search store, code, or offer...',
      );
  String discountsAllBrandsChip(int count) =>
      _pick('همه برندها (${digits(count)})', 'All Brands ($count)');
  String get discountsAllTopicsChip => _pick('همه موضوعات', 'All Topics');
  String discountTopicLabel(DiscountTopic topic) {
    return switch (topic) {
      DiscountTopic.food => _pick('غذا و سوپرمارکت', 'Food & Grocery'),
      DiscountTopic.transport => _pick('تاکسی و سفر', 'Ride & Travel'),
      DiscountTopic.insurance => _pick('بیمه', 'Insurance'),
      DiscountTopic.shopping => _pick('خرید آنلاین', 'Online Shopping'),
      DiscountTopic.digital => _pick('آموزش و سرگرمی', 'Learning & Media'),
      DiscountTopic.other => _pick('سایر', 'Other'),
    };
  }

  String get discountsHasCodeFilter => _pick('دارای کد', 'With Code');
  String get discountsExpiringSoonFilter =>
      _pick('رو به اتمام', 'Expiring Soon');
  String get discountsSortNearest =>
      _pick('نزدیک‌ترین به انقضا', 'Expiring Soonest');
  String get discountsSortNewest => _pick('جدیدترین پیامک', 'Newest First');
  String get discountsSortTooltip => _pick('مرتب‌سازی', 'Sort');

  String discountCopyCodeLabel(String code) =>
      _pick('کپی کد: $code', 'Copy: $code');
  String discountCodeCopied(String code) => _pick(
        'کد تخفیف $code در حافظه کپی شد',
        'Promo code $code copied to clipboard',
      );
  String get discountOpenLinkLabel => _pick('مشاهده / خرید', 'Open Link');
  String get discountOpenLinkFailed => _pick(
        'امکان باز کردن لینک وجود ندارد',
        'Could not open this link',
      );
  String get discountOtherStore => _pick('فروشگاه', 'Store');
  String get discountRecent30DaysLabel =>
      _pick('ثبت‌شده در ۳۰ روز اخیر', 'Received in last 30 days');
  String get discountExpiresToday => _pick('فقط تا پایان امروز', 'Ends today');
  String get discountExpiresTomorrow =>
      _pick('فقط تا فردا', 'Ends tomorrow');
  String discountExpiresInDays(int days) =>
      _pick('${digits(days)} روز مانده', '$days days left');
  String discountExpiresInHours(int hours) =>
      _pick('${digits(hours)} ساعت مانده', '$hours hours left');

  String get discountsEmptyTitle => _pick(
        'تخفیف فعالی پیدا نشد',
        'No active discounts found',
      );
  String get discountsEmptySubtitle => _pick(
        'تخفیف‌های معتبر پیامک‌های شما به‌صورت خودکار اینجا دسته‌بندی می‌شوند.',
        'Valid discount SMS offers from your inbox appear here automatically.',
      );
  String get discountsEmptyFilterTitle => _pick(
        'تخفیفی با این فیلتر پیدا نشد',
        'No matching active discounts',
      );
  String get discountsEmptyFilterSubtitle => _pick(
        'عبارت جستجو یا فیلتر برند و موضوع را تغییر دهید.',
        'Try clearing your search or changing brand/topic filters.',
      );
  String get discountsClearFilters =>
      _pick('پاک کردن فیلترها', 'Clear Filters');

  // ── Contacts & Chat ──

  String get contactsSearchHint => _pick(
        'جستجو در نام مخاطب، شماره یا متن پیام...',
        'Search contact name, number, or message...',
      );
  String conversationCountLabel(int count) {
    if (isPersian) return digits('$count گفتگو');
    return count == 1 ? '1 chat' : '$count chats';
  }

  String contactsLoadError(Object err) => _pick(
        'خطا در بارگذاری گفتگوها: $err',
        'Failed to load conversations: $err',
      );
  String get contactsEmptySearchTitle =>
      _pick('گفتگویی پیدا نشد', 'No conversations found');
  String get contactsEmptySearchSubtitle =>
      _pick('عبارت دیگری را جستجو کنید.', 'Try searching for another term.');
  String get contactsEmptyTitle => _pick(
        'هنوز گفتگویی با مخاطبین ثبت نشده است',
        'No contact conversations yet',
      );
  String get contactsEmptySubtitle => _pick(
        'پیام‌های ارسالی و دریافتی مخاطبین دفترچه تلفن در اینجا نمایش داده می‌شوند.',
        'Sent and received SMS with your saved contacts will appear here.',
      );

  String get youPrefix => _pick('شما: ', 'You: ');
  String get yesterday => _pick('دیروز', 'Yesterday');
  String get today => _pick('امروز', 'Today');
  String get pinConversationTooltip => _pick('پین کردن گفتگو', 'Pin chat');
  String get contactsDebugTooltip =>
      _pick('گفتگوهای آزمایشی مخاطبین', 'Demo Contact Chats');
  String get contactsDebugSeed => _pick(
        'تولید ۴ گفتگوی آزمایشی مخاطبین',
        'Generate 4 Demo Contact Chats',
      );
  String get contactsDebugClear => _pick(
        'حذف گفتگوهای آزمایشی مخاطبین',
        'Clear Demo Contact Chats',
      );
  String contactsDebugSeeded(int count) => _pick(
        '${digits(count)} پیامک گفتگوی آزمایشی اضافه شد',
        'Added $count demo contact messages',
      );
  String contactsDebugCleared(int deleted) => _pick(
        '${digits(deleted)} پیامک آزمایشی مخاطبین حذف شد',
        'Removed $deleted demo contact messages',
      );

  String get chatMenuTooltip => _pick('تنظیمات گفتگو', 'Chat Options');
  String get chatSearch => _pick('جستجو در چت', 'Search in Chat');
  String get chatCloseSearch => _pick('بستن جستجو', 'Close Search');
  String get chatContactDetails => _pick('جزئیات مخاطب', 'Contact Details');
  String get chatCall => _pick('تماس تلفنی', 'Call');
  String get chatSimFilter => _pick('فیلتر سیم‌کارت', 'Filter by SIM');
  String get chatSearchHint =>
      _pick('جستجو در پیام‌های این چت...', 'Search in this conversation...');
  String chatSearchEmpty(String query) => _pick(
        'نتیجه‌ای برای «$query» یافت نشد.',
        'No matches found for "$query".',
      );
  String get chatEmpty =>
      _pick('پیامی در این گفتگو ثبت نشده است.', 'No messages in this chat.');
  String get messageCopied => _pick('متن پیام کپی شد', 'Message text copied');
  String get dialerUnavailable => _pick(
        'امکان باز کردن شماره‌گیر وجود ندارد',
        'Unable to open phone dialer',
      );
  String get simFilterSheetTitle =>
      _pick('فیلتر بر اساس سیم‌کارت', 'Filter by SIM Card');
  String get simFilterAll => _pick('همه سیم‌کارت‌ها', 'All SIM Cards');
  String simFilterOnly(int slot) =>
      _pick('فقط سیم‌کارت ${digits(slot)}', 'SIM $slot Only');
  String get copyNumberTooltip => _pick('کپی شماره', 'Copy number');
  String get numberCopied => _pick('شماره مخاطب کپی شد', 'Phone number copied');
  String get totalChatMessages => _pick('کل پیام‌های گفتگو', 'Total Messages');
  String get receivedMessagesCount =>
      _pick('پیام‌های دریافتی', 'Received Messages');
  String get sentMessagesCount => _pick('پیام‌های ارسالی', 'Sent Messages');
  String get simSplitLabel => _pick('سیم‌کارت ۱ / سیم‌کارت ۲', 'SIM 1 / SIM 2');
  String get firstToLastMessage =>
      _pick('اولین تا آخرین پیام', 'First to Last Message');
  String get callContact => _pick('تماس با مخاطب', 'Call Contact');
  String dateRangeBetween(String first, String last) =>
      _pick('$first  تا  $last', '$first  to  $last');

  // ── Bank Names & Financial Insights ──

  static const Map<String, String> _bankNamesEn = {
    'بلوبانک': 'BluBank',
    'ویپاد': 'Wepod',
    'بانکینو': 'Bankino',
    'بانک ملت': 'Bank Mellat',
    'بانک ملی': 'Bank Melli',
    'بانک صادرات': 'Bank Saderat',
    'بانک سامان': 'Bank Saman',
    'بانک پاسارگاد': 'Bank Pasargad',
    'بانک تجارت': 'Bank Tejarat',
    'بانک سپه': 'Bank Sepah',
    'بانک مسکن': 'Bank Maskan',
    'بانک کشاورزی': 'Bank Keshavarzi',
    'بانک رفاه': 'Bank Refah',
    'بانک پارسیان': 'Parsian Bank',
    'بانک اقتصاد نوین': 'EN Bank',
    'بانک شهر': 'Shahr Bank',
    'بانک آینده': 'Ayandeh Bank',
    'بانک دی': 'Bank Day',
    'بانک سرمایه': 'Sarmayeh Bank',
    'بانک رسالت': 'Resalat Bank',
    'بانک مهر ایران': 'Mehr Iran Bank',
    'بانک کارآفرین': 'Karafarin Bank',
    'بانک سینا': 'Sina Bank',
    'بانک گردشگری': 'Tourism Bank',
    'بانک ایران زمین': 'Iran Zamin Bank',
    'پست بانک': 'Post Bank',
    'بانک توسعه تعاون': 'Tosee Taavon Bank',
    'بانک خاورمیانه': 'Middle East Bank',
    'بانک صنعت و معدن': 'Industry & Mine Bank',
    'بانک انصار': 'Ansar Bank',
    'بانک حکمت': 'Hekmat Bank',
    'سایر بانک‌ها': 'Other Banks',
    'بانک ناشناس': 'Unknown Bank',
  };

  String bankName(String canonicalName) {
    if (isPersian) return canonicalName;
    return _bankNamesEn[canonicalName] ?? canonicalName;
  }

  String get unknownBank => _pick('بانک ناشناس', 'Unknown Bank');
  String get allBanksFilter => _pick('همه بانک‌ها', 'All Banks');
  String get insightsTitle =>
      _pick('تراکنش‌ها و آمار مالی', 'Transactions & Insights');
  String get bankDebugTooltip =>
      _pick('داده‌های آزمایشی بانک‌ها', 'Demo Bank Data');
  String get bankDebugSeed => _pick(
        'تولید ۵۰ تراکنش نمونه (۱۰ بانک / ۱۲ ماه)',
        'Generate 50 Sample Bank SMS (10 Banks / 12 Months)',
      );
  String get bankDebugClear =>
      _pick('حذف تراکنش‌های آزمایشی', 'Clear Demo Bank Transactions');
  String bankDebugSeeded(int count) => _pick(
        '${digits(count)} تراکنش آزمایشی از ۱۰ بانک در ۱۲ ماه اضافه شد',
        'Added $count demo transactions across 10 banks & 12 months',
      );
  String bankDebugCleared(int deleted) => _pick(
        '${digits(deleted)} تراکنش آزمایشی حذف شد',
        'Removed $deleted demo transactions',
      );

  String timeFilterLabel(InsightsTimeFilter filter) {
    return switch (filter) {
      InsightsTimeFilter.today => _pick('امروز', 'Today'),
      InsightsTimeFilter.currentMonth => _pick('ماه جاری', 'This Month'),
      InsightsTimeFilter.last3Months => _pick('۳ ماه اخیر', 'Last 3 Months'),
      InsightsTimeFilter.last6Months => _pick('۶ ماه اخیر', 'Last 6 Months'),
      InsightsTimeFilter.lastYear => _pick('یک سال اخیر', 'Last Year'),
      InsightsTimeFilter.custom => _pick('بازه دلخواه', 'Custom Range'),
    };
  }

  String txFilterLabel(InsightsTxFilter filter) {
    return switch (filter) {
      InsightsTxFilter.all => _pick('همه', 'All'),
      InsightsTxFilter.credit => _pick('واریز', 'Income'),
      InsightsTxFilter.debit => _pick('برداشت', 'Expense'),
    };
  }

  String dateRangeSummary(JalaliDate start, JalaliDate end) {
    final s = formatJalali(start);
    if (start == end) {
      return _pick('تاریخ: $s', 'Date: $s');
    }
    final e = formatJalali(end);
    return _pick('بازه: $s تا $e', 'Range: $s to $e');
  }

  String simFilterBanner(int slot) => _pick(
        'فیلتر: سیم‌کارت ${digits(slot)}',
        'Filter: SIM $slot',
      );

  String get singleBankBalanceTitle =>
      _pick('موجودی مانده', 'Account Balance');
  String get portfolioBalanceTitle =>
      _pick('مجموع کل موجودی بانک‌ها', 'Total Bank Balances');

  String noBalanceSmsForBank(String localizedBank) => _pick(
        'هنوز پیامکی با عدد «مانده» یا «موجودی» برای $localizedBank ثبت نشده است.',
        'No balance SMS recorded yet for $localizedBank.',
      );
  String get noBalanceSmsAll => _pick(
        'هنوز پیامکی با عدد «مانده» یا «موجودی» در دیتابیس ثبت نشده است.',
        'No SMS containing an account balance has been saved yet.',
      );

  String banksWithBalanceCount(int count) => _pick(
        'مجموع ${digits(count)} بانک دارای مانده',
        'Total across $count banks with balances',
      );
  String lastUpdateLabel(DateTime dt) => _pick(
        'آخرین به‌روزرسانی: ${formatDateTimeCompact(dt)}',
        'Last updated: ${formatDateTimeCompact(dt)}',
      );
  String get otherAccounts => _pick('سایر حساب‌ها', 'Other accounts');

  String get monthlyChartTitle =>
      _pick('نمودار ماهانه واریز و برداشت', 'Monthly Income vs Expense');
  String get depositLabel => _pick('واریز', 'Income');
  String get withdrawalLabel => _pick('برداشت', 'Expense');
  String monthDetailHeader(MonthlyCashFlow m) {
    final jMonth = JalaliDate(m.year, m.month, 1);
    final monthTitle = jMonth.formatMonthYear(isPersian: isPersian);
    if (isPersian) {
      return '$monthTitle (${digits(m.transactionCount)} تراکنش)';
    }
    return '$monthTitle (${m.transactionCount} tx)';
  }

  String get noChartTransactions => _pick(
        'در این بازه زمانی تراکنش مالی ثبت نشده است.',
        'No financial transactions recorded in this period.',
      );

  String get summaryCardTitle => _pick('خلاصه گردش مالی', 'Cash Flow Summary');
  String summaryCardTitleForBank(String localizedBank) =>
      _pick('گردش مالی • $localizedBank', 'Cash Flow • $localizedBank');
  String get totalDeposits => _pick('مجموع واریز', 'Total Income');
  String get totalWithdrawals => _pick('مجموع برداشت', 'Total Expense');
  String netBalanceWithCount(int count) => _pick(
        'تراز خالص (${digits(count)} تراکنش مبلغ‌دار)',
        'Net Balance ($count transactions)',
      );

  String bankTransactionsHeader(int count) => _pick(
        'تراکنش‌های بانکی (${digits(count)})',
        'Bank Transactions ($count)',
      );
  String noBankTxInRangeForBank(String localizedBank) => _pick(
        'تراکنشی برای $localizedBank در این بازه یافت نشد',
        'No transactions found for $localizedBank in this range',
      );
  String get noBankTxInRange => _pick(
        'پیامک بانکی در این بازه یافت نشد',
        'No bank transactions found in this range',
      );
  String get changeBankOrRangeHint => _pick(
        'فیلتر بانک یا بازه زمانی را تغییر دهید.',
        'Try changing the bank filter or date range.',
      );
  String historySyncingLabel(int importedCount, {required bool isFull}) {
    if (importedCount > 0) {
      return _pick(
        'در حال دریافت پیامک‌های ${isFull ? 'قدیمی‌تر' : 'یک سال اخیر'} (${digits(importedCount)} پیامک)...',
        'Syncing ${isFull ? 'older' : 'past-year'} SMS ($importedCount imported)...',
      );
    }
    return _pick(
      'در حال بررسی و همگام‌سازی پیامک‌های ماه‌های قبل...',
      'Checking and syncing past months SMS...',
    );
  }

  String get loadOlderHistoryButton => _pick(
        'بارگذاری پیامک‌های قدیمی‌تر از ۱ سال',
        'Load SMS older than 1 year',
      );

  String olderHistoryDoneMessage(int importedCount) {
    if (importedCount > 0) {
      return _pick(
        '${digits(importedCount)} پیامک قدیمی‌تر خوانده و دسته‌بندی شد.',
        'Imported and sorted $importedCount older SMS messages.',
      );
    }
    return _pick(
      'همه پیامک‌های قدیمی‌تر قبلاً دریافت شده‌اند.',
      'All older SMS messages are already synced.',
    );
  }

  String get bankNotificationFallback =>
      _pick('اطلاع‌رسانی بانکی', 'Bank Notice');
  String balanceLine(int balanceRial, CurrencyUnit unit) {
    final amount = formatCurrency(balanceRial, unit);
    return _pick('مانده: $amount', 'Balance: $amount');
  }

  // ── Shamsi Date Range Picker Dialog ──

  String get shamsiDialogTitle =>
      _pick('انتخاب بازه زمانی شمسی', 'Select Shamsi Date Range');
  String get selectStartDate =>
      _pick('تاریخ شروع را انتخاب کنید', 'Select start date');
  String selectedStartPickEnd(JalaliDate start) {
    final s = formatJalali(start);
    return _pick('از $s — تاریخ پایان را انتخاب کنید', 'From $s — select end date');
  }

  String selectedRangeText(JalaliDate start, JalaliDate end) {
    final s = formatJalali(start);
    final e = formatJalali(end);
    return _pick('از $s تا $e', 'From $s to $e');
  }

  String get prevMonthTooltip => _pick('ماه قبل', 'Previous month');
  String get nextMonthTooltip => _pick('ماه بعد', 'Next month');
  String get cancel => _pick('انصراف', 'Cancel');
  String get confirmRange => _pick('تایید بازه', 'Apply Range');

  // ── Settings ──

  String get settingsTitle => _pick('تنظیمات', 'Settings');
  String get appVersionOffline => _pick(
        'نسخه ۱.۰.۰ (آفلاین و امن)',
        'Version 1.0.0 (Offline & Secure)',
      );
  String get sectionAppearance => _pick('ظاهر و نمایش', 'Appearance & Display');
  String get themeSettingTitle => _pick('تم برنامه', 'App Theme');
  String themeModeLabel(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => _pick('روشن (سفید)', 'Light'),
      ThemeMode.dark => _pick('تیره (دارک)', 'Dark'),
      ThemeMode.system =>
        _pick('پیروی از تم سیستم (روشن / تیره)', 'Follow System'),
    };
  }

  String get chooseThemeTitle => _pick('انتخاب تم برنامه', 'Choose App Theme');
  String get themeLightTitle => _pick('تم روشن (سفید)', 'Light Theme');
  String get themeLightSubtitle => _pick(
        'پس‌زمینه روشن برای استفاده در روز',
        'Bright background for daytime use',
      );
  String get themeDarkTitle => _pick('تم تیره (دارک)', 'Dark Theme');
  String get themeDarkSubtitle => _pick(
        'پس‌زمینه تیره و راحت برای چشم در شب',
        'Dark background comfortable for night use',
      );
  String get themeSystemTitle => _pick('هماهنگ با سیستم', 'System Default');
  String get themeSystemSubtitle => _pick(
        'تغییر خودکار بر اساس تنظیمات گوشی',
        'Switch automatically with device settings',
      );
  String get darkModeSwitchTitle =>
      _pick('حالت تیره (Dark Mode)', 'Dark Mode');
  String get darkModeEnabled => _pick('تم تیره فعال است', 'Dark theme active');
  String get darkModeDisabled =>
      _pick('تم روشن فعال است', 'Light theme active');

  String get languageSettingTitle => _pick('زبان برنامه', 'App Language');
  String get currentLanguageName => _pick('فارسی', 'English');
  String get chooseLanguageTitle =>
      _pick('انتخاب زبان برنامه', 'Choose Language');
  String get persianLanguageTitle => 'فارسی (پیش‌فرض)';
  String get persianLanguageSubtitle =>
      'رابط کاربری راست‌به‌چپ با تقویم و اعداد فارسی';
  String get englishLanguageTitle => 'English';
  String get englishLanguageSubtitle =>
      'Left-to-right UI with Shamsi dates and English numerals';

  String get fontSettingTitle => _pick('فونت', 'Font');
  String get fontSettingSubtitle =>
      _pick('وزیرمتن (Vazirmatn)', 'Vazirmatn');

  String get sectionSecurity =>
      _pick('امنیت و حریم خصوصی', 'Security & Privacy');
  String get biometricTitle => _pick('قفل بیومتریک', 'Biometric Lock');
  String get biometricSubtitle => _pick(
        'ورود با اثر انگشت، رمز گوشی یا پین ۴ رقمی',
        'Unlock with fingerprint, device lock, or 4-digit PIN',
      );
  String biometricEnabledSubtitle(BiometricLockScope scope) => _pick(
        'فعال (${lockScopeLabel(scope)})',
        'Active (${lockScopeLabel(scope)})',
      );
  String get lockScopeTitle => _pick('محدوده قفل امنیتی', 'Lock Scope');
  String get chooseLockScopeTitle =>
      _pick('انتخاب محدوده قفل', 'Choose Lock Scope');
  String get lockScopeFullAppTitle => _pick('کل برنامه', 'Entire App');
  String get lockScopeFullAppSubtitle => _pick(
        'درخواست قفل یک‌بار هنگام باز کردن برنامه',
        'Lock once when opening the app',
      );
  String get lockScopeFinancialTitle =>
      _pick('فقط بخش‌های مالی', 'Financial Sections Only');
  String get lockScopeFinancialSubtitle => _pick(
        'محافظت از پوشه «بانکی» و صفحه «تراکنش‌ها و آمار مالی»',
        'Protect the Banking folder and Financial Insights tab',
      );
  String lockScopeLabel(BiometricLockScope scope) {
    return switch (scope) {
      BiometricLockScope.fullApp => lockScopeFullAppTitle,
      BiometricLockScope.financialOnly => lockScopeFinancialTitle,
    };
  }

  String get backupPinTitle => _pick('پین جایگزین ۴ رقمی', 'Backup 4-Digit PIN');
  String get backupPinSetSubtitle => _pick(
        'تنظیم شده • برای تغییر یا حذف لمس کنید',
        'Configured • Tap to change or remove',
      );
  String get backupPinNotSetSubtitle => _pick(
        'جایگزین ورود برای دستگاه‌های بدون اثر انگشت یا رمز گوشی',
        'Fallback unlock for devices without biometrics or screen lock',
      );
  String get backupPinActionsTitle =>
      _pick('مدیریت پین جایگزین', 'Manage Backup PIN');
  String get changeBackupPin => _pick('تغییر پین ۴ رقمی', 'Change 4-Digit PIN');
  String get setBackupPinAction =>
      _pick('تنظیم پین ۴ رقمی', 'Set 4-Digit PIN');
  String get removeBackupPin => _pick('حذف پین جایگزین', 'Remove Backup PIN');
  String get backupPinRequiredForLock => _pick(
        'این دستگاه رمز یا اثر انگشت فعال ندارد؛ لطفاً یک پین ۴ رقمی تعریف کنید.',
        'No screen lock or biometric is enrolled; please set a 4-digit backup PIN.',
      );
  String get setupPinTitle => _pick('تنظیم پین ۴ رقمی', 'Set 4-Digit PIN');
  String get confirmPinTitle =>
      _pick('تکرار پین ۴ رقمی', 'Confirm 4-Digit PIN');
  String get enterNewPinSubtitle =>
      _pick('یک پین ۴ رقمی انتخاب کنید', 'Choose a 4-digit PIN');
  String get confirmNewPinSubtitle =>
      _pick('پین ۴ رقمی را دوباره وارد کنید', 'Re-enter your 4-digit PIN');
  String get pinsDoNotMatch =>
      _pick('پین‌های واردشده یکسان نیستند', 'PINs do not match');
  String get verifyPinTitle => _pick('تأیید پین ۴ رقمی', 'Verify 4-Digit PIN');
  String get enterPinSubtitle =>
      _pick('پین ۴ رقمی برنامه را وارد کنید', 'Enter your 4-digit app PIN');
  String get incorrectPinError =>
      _pick('پین واردشده نادرست است', 'Incorrect PIN');
  String get useAppPinButton => _pick('ورود با پین ۴ رقمی', 'Use 4-Digit PIN');
  String get useBiometricButton => _pick(
        'باز کردن قفل با بیومتریک / رمز گوشی',
        'Unlock with Biometrics / Device Lock',
      );
  String get lockAppTitle => _pick('برنامه قفل است', 'App Locked');
  String get lockAppSubtitle => _pick(
        'برای مشاهده پیامک‌ها هویت خود را تأیید کنید.',
        'Verify your identity to access your messages.',
      );
  String get lockFinancialTitle =>
      _pick('بخش مالی قفل است', 'Financial Section Locked');
  String get lockFinancialSubtitle => _pick(
        'برای مشاهده پیامک‌های بانکی و آمار مالی هویت خود را تأیید کنید.',
        'Verify your identity to view banking SMS and insights.',
      );
  String get biometricPromptTitle => _pick('تأیید هویت', 'Verify Identity');
  String get biometricPromptUnlockAppSubtitle => _pick(
        'برای ورود به مدیریت پیامک احراز هویت کنید',
        'Authenticate to open SMS Manager',
      );
  String get biometricPromptUnlockFinanceSubtitle => _pick(
        'برای دسترسی به بخش مالی احراز هویت کنید',
        'Authenticate to view financial data',
      );
  String get biometricPromptSettingsSubtitle => _pick(
        'برای تغییر تنظیمات امنیتی احراز هویت کنید',
        'Authenticate to change security settings',
      );
  String get biometricUnavailableNotice => _pick(
        'احراز هویت سیستم در دسترس نیست؛ لطفاً از پین ۴ رقمی استفاده کنید.',
        'Device authentication is unavailable; use your 4-digit PIN.',
      );
  String get biometricUnavailableNoPinNotice => _pick(
        'قفل صفحه‌نمایش گوشی و پین جایگزین فعال نیستند. برای باز کردن قفل، قفل گوشی را در تنظیمات اندروید فعال کرده و دوباره تلاش کنید.',
        'No device screen lock or backup PIN is available. Re-enable a screen lock in Android Settings and tap Retry.',
      );
  String get biometricEnabledNotice =>
      _pick('قفل امنیتی با موفقیت فعال شد', 'Security lock enabled');
  String get biometricDisabledNotice =>
      _pick('قفل امنیتی غیرفعال شد', 'Security lock disabled');
  String get backupPinSavedNotice =>
      _pick('پین ۴ رقمی ذخیره شد', '4-digit PIN saved');
  String get backupPinRemovedNotice =>
      _pick('پین ۴ رقمی حذف شد', '4-digit PIN removed');
  String get authRequiredCancelled => _pick(
        'تأیید هویت انجام نشد؛ تغییری اعمال نگردید.',
        'Authentication cancelled; no changes applied.',
      );
  String get cannotRemoveLastPinNotice => _pick(
        'تا زمانی که قفل بدون رمز گوشی روشن است، امکان حذف پین جایگزین وجود ندارد.',
        'Cannot remove backup PIN while lock is active without a system screen lock.',
      );
  String get notificationsTitle => _pick('اعلان‌ها', 'Notifications');
  String get notificationsSubtitle => _pick(
        'اعلان برای پیامک‌های جدید و دسته‌بندی‌شده',
        'Notify for incoming categorized SMS',
      );
  String get notificationsDisabledSubtitle => _pick(
        'خاموش — هیچ اعلانی روی گوشی نمایش داده نمی‌شود',
        'Off — no notifications will be shown',
      );
  String get notificationsEnabledNotice =>
      _pick('اعلان‌های پیامک فعال شد', 'SMS notifications enabled');
  String get notificationsDisabledNotice => _pick(
        'اعلان‌های پیامک غیرفعال شد',
        'SMS notifications disabled',
      );
  String get notificationsPermissionDenied => _pick(
        'برای فعال‌سازی اعلان‌ها، اجازه ارسال اعلان لازم است.',
        'Notification permission is required to enable alerts.',
      );
  String get notificationsPermissionPermanentlyDenied => _pick(
        'دسترسی اعلان مسدود شده است؛ لطفاً از تنظیمات گوشی فعال کنید.',
        'Notification permission is blocked; please enable it in app settings.',
      );

  String get sectionData =>
      _pick('مدیریت داده و دسته‌بندی', 'Data & Classification');
  String get customRulesTitle => _pick('قوانین سفارشی کاربر', 'Custom Rules');
  String get customRulesSubtitle => _pick(
        'تعریف قانون دسته‌بندی برای سرشماره یا کلمه کلیدی',
        'Route senders or keywords to chosen folders',
      );
  String customRulesActiveCountSubtitle(int activeCount, int totalCount) {
    if (totalCount == 0) return customRulesSubtitle;
    if (isPersian) {
      return digits('$activeCount قانون فعال از $totalCount قانون');
    }
    return '$activeCount active of $totalCount ${totalCount == 1 ? 'rule' : 'rules'}';
  }

  String get rulesPriorityHint => _pick(
        'قوانین از بالا به پایین بررسی می‌شوند و بالاتر از دسته‌بندی خودکار هستند. برای تغییر اولویت، بکشید.',
        'Rules evaluate top-to-bottom above auto-classification. Drag to reorder priority.',
      );
  String get noCustomRulesTitle =>
      _pick('هنوز قانونی تعریف نشده است', 'No Custom Rules Yet');
  String get noCustomRulesSubtitle => _pick(
        'می‌توانید تعیین کنید پیامک‌های یک سرشماره یا شامل یک کلمه کلیدی خاص همیشه به چه پوشه‌ای بروند.',
        'Specify which folder messages from a sender or matching keywords should always go into.',
      );
  String get addRuleButton => _pick('افزودن قانون', 'Add Rule');
  String get newRuleTitle => _pick('قانون جدید', 'New Rule');
  String get editRuleTitle => _pick('ویرایش قانون', 'Edit Rule');
  String get targetFolderLabel => _pick('پوشه مقصد', 'Target Folder');
  String get matchConditionLabel => _pick('شرط تطابق', 'Match Condition');
  String ruleMatchModeLabel(CustomRuleMatchMode mode) {
    return switch (mode) {
      CustomRuleMatchMode.senderOnly => _pick('سرشماره', 'Sender'),
      CustomRuleMatchMode.keywordOnly => _pick('کلمه کلیدی', 'Keyword'),
      CustomRuleMatchMode.senderAndKeyword =>
        _pick('هر دو', 'Both'),
    };
  }

  String get senderPatternLabel =>
      _pick('شماره یا سرشماره فرستنده', 'Sender / Short Code');
  String get senderPatternHint => _pick(
        'مثال: 300077 یا 09123456789 یا Digikala',
        'e.g. 300077, 09123456789, or Digikala',
      );
  String get keywordsLabel =>
      _pick('کلمات کلیدی در متن (با ویرگول جدا کنید)', 'Body Keywords (comma-separated)');
  String get keywordsHint => _pick(
        'مثال: فاکتور، سفارش، کد پیگیری',
        'e.g. invoice, order, voucher',
      );
  String get ruleNameOptionalLabel =>
      _pick('نام قانون (اختیاری)', 'Rule Name (Optional)');
  String get ruleNameOptionalHint => _pick(
        'مثال: پیامک‌های شرکت آب',
        'e.g. Water Utility Bills',
      );
  String get applyToContactsLabel => _pick(
        'اعمال روی پیام‌های مخاطبین ذخیره‌شده',
        'Also apply to saved contacts',
      );
  String get applyToContactsSubtitle => _pick(
        'در حالت عادی، پیام مخاطبین در پوشه «مخاطبین» باقی می‌ماند.',
        'By default, saved contacts stay in the Contacts folder.',
      );
  String get includesContactsBadge => _pick('شامل مخاطبین', 'Includes contacts');
  String get saveRuleButton => _pick('ذخیره قانون', 'Save Rule');
  String get deleteRuleAction => _pick('حذف قانون', 'Delete Rule');
  String get editRuleAction => _pick('ویرایش', 'Edit');
  String get senderRequiredError => _pick(
        'لطفاً سرشماره یا فرستنده را وارد کنید.',
        'Please enter a sender or short code.',
      );
  String get keywordRequiredError => _pick(
        'لطفاً حداقل یک کلمه کلیدی وارد کنید.',
        'Please enter at least one keyword.',
      );
  String ruleFromSenderSummary(String sender) =>
      _pick('فرستنده: $sender', 'From: $sender');
  String ruleKeywordsSummary(List<String> keywords) => _pick(
        'کلمات کلیدی: ${keywords.join('، ')}',
        'Keywords: ${keywords.join(', ')}',
      );
  String get ruleSavedAskReclassify => _pick(
        'قانون ذخیره شد. روی همه پیام‌های قبلی بازاجرا شود؟',
        'Rule saved. Re-run across existing messages now?',
      );
  String get reclassifyNowAction => _pick('بازاجرا', 'Re-run');

  String get reclassifyTitle =>
      _pick('دسته‌بندی مجدد همه پیام‌ها', 'Re-classify All Messages');
  String get reclassifySubtitle => _pick(
        'بازاجرای قوانین سفارشی و الگوریتم روی کل دیتابیس محلی',
        'Re-apply custom rules and smart classifier across local DB',
      );
  String get reclassifyDialogTitle =>
      _pick('بازاجرای دسته‌بندی کل پیام‌ها', 'Re-classify Local Messages');
  String get reclassifyPreviewLoading => _pick(
        'در حال بررسی پیام‌های دیتابیس محلی...',
        'Analyzing local database messages...',
      );
  String reclassifyTotalScanned(int count) => isPersian
      ? digits('کل پیام‌های بررسی‌شده: $count')
      : 'Total messages scanned: $count';
  String reclassifyMovedCount(int count) => isPersian
      ? digits('تعداد پیام‌های تغییر پوشه: $count')
      : 'Messages changing folder: $count';
  String reclassifyCustomRuleMatched(int count) => isPersian
      ? digits('تطابق با قوانین سفارشی: $count')
      : 'Matched by custom rules: $count';
  String reclassifySkippedManual(int count) => isPersian
      ? digits('تغییرات دستی حفظ‌شده: $count')
      : 'Manual overrides preserved: $count';
  String get reclassifyNoChangesNeeded => _pick(
        'همه پیامک‌ها هم‌اکنون در پوشه صحیح خود قرار دارند.',
        'All messages are already in their matching folders.',
      );
  String get reclassifyExecuteButton =>
      _pick('اجرای دسته‌بندی مجدد', 'Apply Re-classification');
  String reclassifyDoneMessage(int movedCount, int updatedMetaCount) {
    if (movedCount == 0 && updatedMetaCount == 0) {
      return reclassifyNoChangesNeeded;
    }
    if (isPersian) {
      return digits('$movedCount پیام به پوشه جدید منتقل شد');
    }
    return movedCount == 1
        ? '1 message moved to its updated folder'
        : '$movedCount messages moved to updated folders';
  }

  String get moveFolderAction => _pick('تغییر پوشه', 'Move Folder');
  String get createRuleFromSenderAction =>
      _pick('ساخت قانون از فرستنده', 'Create Rule');
  String get chooseFolderForMessageTitle =>
      _pick('انتقال پیام به پوشه دیگر', 'Move Message to Folder');
  String get manualOverrideBadge => _pick('انتخاب دستی', 'Manual');
  String get resetAutoCategoryAction =>
      _pick('بازگشت به دسته‌بندی خودکار', 'Reset to Auto');
  String messageMovedToFolderNotice(String folderName) => _pick(
        'پیام به پوشه «$folderName» منتقل شد',
        'Message moved to "$folderName"',
      );
  String get phaseTwoNotice => _pick(
        'این قابلیت در فاز بعدی فعال می‌شود',
        'This feature will be enabled in a future phase',
      );
  String get backupTitle => _pick('پشتیبان‌گیری و خروجی', 'Backup & Export');
  String get backupSubtitle => _pick(
        'دریافت خروجی دیتابیس محلی (CSV / JSON)',
        'Export local database (CSV / JSON)',
      );
  String get aboutTitle => _pick('درباره برنامه', 'About');
  String get aboutSubtitle => _pick(
        'مدیریت آفلاین پیامک با Clean Architecture و SOLID',
        'Offline SMS Manager built with Clean Architecture & SOLID',
      );

  // ── UI/UX Redesign Additions ──

  String get comingSoonBadge => _pick('به‌زودی', 'Soon');
  String get builtInBadge => _pick('پیش‌فرض', 'Built-in');
  String get unreadSummaryLabel => _pick('خوانده‌نشده', 'Unread');
  String get totalMessagesShortLabel => _pick('کل پیام‌ها', 'Total');
  String get editOrderTooltip =>
      _pick('ویرایش ترتیب پوشه‌ها', 'Edit folder order');
  String get doneEditingTooltip => _pick('پایان چیدمان', 'Done');
  String get reorderHintBanner => _pick(
        'برای جابه‌جایی، کارت را بکشید یا از دکمه‌های بالا/پایین استفاده کنید.',
        'Drag cards or use move buttons to reorder folders.',
      );
  String get moveUpAction => _pick('انتقال به بالا', 'Move Up');
  String get moveDownAction => _pick('انتقال به پایین', 'Move Down');
  String get copyOtpAction => _pick('کپی کد', 'Copy Code');
  String otpCopiedNotice(String code) => _pick(
        'کد $code در حافظه کپی شد',
        'Code $code copied to clipboard',
      );
  String get copyTextAction => _pick('کپی متن', 'Copy Text');
  String get chatCallTooltip => _pick('تماس با مخاطب', 'Call contact');
  String get readOnlyChatBanner => _pick(
        'نمایش فقط‌خواندنی • برای ارسال، از تماس یا اپ پیامک گوشی استفاده کنید',
        'Read-only archive • Use Dial or default SMS app to reply',
      );
  String get pinBackspaceLabel => _pick('پاک کردن رقم', 'Backspace');
  String get financialVaultBadge =>
      _pick('گاوصندوق امن مالی', 'Protected Financial Vault');
  String get appLockVaultBadge =>
      _pick('محافظت حریم خصوصی', 'Privacy Protection');
  String get netCashflowLabel => _pick('خالص دوره', 'Period Net');
  String get selectedMonthSummaryLabel =>
      _pick('جزئیات ماه انتخاب‌شده', 'Selected Month');
  String get openSearchSemantic =>
      _pick('باز کردن جستجوی همه پیام‌ها', 'Search all SMS messages');
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      LocaleController.supportedLocales.any((l) => l.languageCode == locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) {
    final resolved =
        locale.languageCode == 'en' ? AppLocalizations.en : AppLocalizations.fa;
    return SynchronousFuture<AppLocalizations>(resolved);
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) =>
      false;
}

extension BuildContextL10n on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
