import '../../domain/entities/message_entity.dart';
import '../../domain/repositories/message_repository.dart';
import 'jalali_date.dart';
import 'phone_normalizer.dart';

/// Generates 10 varied Persian discount SMS records for local QA/testing.
///
/// Covers expired and active numeric Jalali dates, month-name Jalali dates,
/// relative deadlines (`۲۴ ساعت`, `پایان امشب`, `۳ روز مهلت`), and undated
/// offers across dual SIM slots without altering real Android SMS `smsId > 0`
/// sync watermarks.
class DebugDiscountSmsSeeder {
  const DebugDiscountSmsSeeder({
    required this.repository,
  });

  static const int minDemoSmsId = -899999;
  static const int maxDemoSmsId = -800001;

  final IMessageRepository repository;

  /// Inserts or refreshes 10 varied discount SMS records anchored to [now].
  Future<int> seedSampleDiscountData({DateTime? now}) async {
    final anchor = now ?? DateTime.now();
    final todayJalali = JalaliDate.fromDateTime(anchor);

    JalaliDate jalaliPlusDays(int days) =>
        JalaliDate.fromDateTime(anchor.add(Duration(days: days)));

    String shortJalali(JalaliDate date) {
      final yy = (date.year % 100).toString().padLeft(2, '0');
      final mm = date.month.toString().padLeft(2, '0');
      final dd = date.day.toString().padLeft(2, '0');
      return '$yy/$mm/$dd';
    }

    final expiredFullDate = jalaliPlusDays(-5).formatNumeric();
    final rangeStart = jalaliPlusDays(-10).formatNumeric();
    final rangeEnd = jalaliPlusDays(-2).formatNumeric();
    final expiredNamed = jalaliPlusDays(-3);
    final activeShort = shortJalali(jalaliPlusDays(10));
    final activeNamed = jalaliPlusDays(8);

    final samples = <({
      int smsId,
      String address,
      String body,
      DateTime date,
      int simSlot,
      bool isRead,
    })>[
      (
        smsId: -800001,
        address: 'Digikala',
        body:
            'دیجی‌کالا: کد تخفیف ۵۰٪ برای خرید بالای ۵۰۰ هزار تومان. کد: DIGI50 اعتبار تا $expiredFullDate',
        date: anchor.subtract(const Duration(days: 10)),
        simSlot: 1,
        isRead: true,
      ),
      (
        smsId: -800002,
        address: 'Banimode',
        body:
            'بانی‌مد: جشنواره پاییزه با ۴۰٪ تخفیف ویژه از $rangeStart تا $rangeEnd کد: BANI40',
        date: anchor.subtract(const Duration(days: 12)),
        simSlot: 2,
        isRead: false,
      ),
      (
        smsId: -800003,
        address: 'Tapsi',
        body:
            'تپسی: ۴۵ درصد تخفیف ویژه مشتریان وفادار فقط تا ${expiredNamed.day} ${expiredNamed.monthName} ماه. کد: TAP45',
        date: anchor.subtract(const Duration(days: 7)),
        simSlot: 1,
        isRead: true,
      ),
      (
        smsId: -800004,
        address: 'Fidibo',
        body:
            'فیدیبو: بن تخفیف ۶۰ درصدی کتاب الکترونیک فقط تا ۲۴ ساعت پس از دریافت پیامک. کد: FIDI60',
        date: anchor.subtract(const Duration(hours: 36)),
        simSlot: 2,
        isRead: false,
      ),
      (
        smsId: -800005,
        address: 'Khanoumi',
        body:
            'خانومی: تخفیف ویژه محصولات آرایشی و بهداشتی فقط تا پایان امشب! کد: KHANOM',
        date: anchor.subtract(const Duration(days: 2)),
        simSlot: 1,
        isRead: true,
      ),
      (
        smsId: -800006,
        address: 'Snapp',
        body: 'اسنپ: ۳۰٪ تخفیف ویژه کد: SNAPP30 فقط تا $activeShort معتبر است.',
        date: anchor.subtract(const Duration(days: 1)),
        simSlot: 1,
        isRead: false,
      ),
      (
        smsId: -800007,
        address: 'SnappFood',
        body:
            'اسنپ‌فود: کد تخفیف ۸۰ هزار تومانی اولین سفارش غذا معتبر تا ${activeNamed.day} ${activeNamed.monthName}. کد: FOOD80',
        date: anchor.subtract(const Duration(hours: 12)),
        simSlot: 2,
        isRead: false,
      ),
      (
        smsId: -800008,
        address: 'Okala',
        body:
            'اکالا: تخفیف ویژه ۲۰٪ خریدهای سوپرمارکتی تا پایان ${todayJalali.monthName} ${todayJalali.year} کد: OKALA20',
        date: anchor.subtract(const Duration(days: 2)),
        simSlot: 1,
        isRead: true,
      ),
      (
        smsId: -800009,
        address: 'Basalam',
        body:
            'باسلام: کوپن ۱۰۰ هزار تومانی خرید اول؛ ۳ روز مهلت استفاده از زمان دریافت پیامک. کد: SALAM100',
        date: anchor.subtract(const Duration(hours: 18)),
        simSlot: 2,
        isRead: false,
      ),
      (
        smsId: -800010,
        address: 'Torob',
        body:
            'ترب: کد تخفیف ۲۵٪ خرید اول بدون محدودیت زمانی: TOROB25 (پشتیبانی ۲۴ ساعته)',
        date: anchor.subtract(const Duration(days: 15)),
        simSlot: 1,
        isRead: true,
      ),
    ];

    final entities = samples
        .map(
          (sample) => MessageEntity(
            smsId: sample.smsId,
            address: sample.address,
            normalizedAddress: normalizePhone(sample.address),
            body: sample.body,
            date: sample.date,
            isRead: sample.isRead,
            simSlot: sample.simSlot,
            senderType: SenderType.service,
            primaryCategory: 'discount',
          ),
        )
        .toList();

    await repository.upsertMessages(entities);
    return entities.length;
  }

  /// Removes only synthetic demo records added by [seedSampleDiscountData].
  Future<int> clearDemoData() {
    return repository.deleteBySmsIdRange(minDemoSmsId, maxDemoSmsId);
  }
}
