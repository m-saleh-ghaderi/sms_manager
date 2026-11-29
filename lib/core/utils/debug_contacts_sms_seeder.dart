import '../../domain/entities/message_entity.dart';
import '../../domain/repositories/message_repository.dart';
import 'phone_normalizer.dart';

/// Generates realistic two-way Persian contact chat messages for QA/testing.
///
/// Uses negative `smsId`s (`-799999..-700001`) so real Android SMS sync
/// watermarks are never affected.
class DebugContactsSmsSeeder {
  const DebugContactsSmsSeeder({
    required this.repository,
  });

  static const int minDemoSmsId = -799999;
  static const int maxDemoSmsId = -700001;

  /// Fallback display names for demo contacts when absent from device Contacts.
  static const Map<String, String> demoContactNames = {
    '09123456789': 'علی رضایی',
    '09129876543': 'سارا محمدی',
    '09351112233': 'مهدی کریمی',
    '09194445566': 'مینا احمدی',
  };

  final IMessageRepository repository;

  /// Inserts or refreshes 12 two-way messages across 4 contacts.
  Future<int> seedSampleContactChats({DateTime? now}) async {
    final anchor = now ?? DateTime.now();

    final samples = <({
      int smsId,
      String address,
      String body,
      DateTime date,
      int simSlot,
      bool isOutgoing,
      bool isRead,
    })>[
      // ── علی رضایی ──
      (
        smsId: -700001,
        address: '09123456789',
        body: 'سلام علی جان، فردا ساعت ۱۰ جلسه داریم یادت نره.',
        date: anchor.subtract(const Duration(days: 2, hours: 3)),
        simSlot: 1,
        isOutgoing: true,
        isRead: true,
      ),
      (
        smsId: -700002,
        address: '09123456789',
        body: 'سلام! حتماً، فایل ارائه رو هم آماده کردم.',
        date: anchor.subtract(const Duration(days: 2, hours: 2, minutes: 45)),
        simSlot: 1,
        isOutgoing: false,
        isRead: true,
      ),
      (
        smsId: -700003,
        address: '09123456789',
        body: 'دمت گرم. من الان رسیدم دفتر، منتظرتم.',
        date: anchor.subtract(const Duration(minutes: 42)),
        simSlot: 2,
        isOutgoing: true,
        isRead: true,
      ),
      (
        smsId: -700004,
        address: '09123456789',
        body: 'منم ۵ دقیقه دیگه می‌رسم بالا.',
        date: anchor.subtract(const Duration(minutes: 18)),
        simSlot: 2,
        isOutgoing: false,
        isRead: false,
      ),

      // ── سارا محمدی ──
      (
        smsId: -700005,
        address: '09129876543',
        body: 'سلام، رسید خرید رو برات پیامک کردم چک کردی؟',
        date: anchor.subtract(const Duration(days: 1, hours: 5)),
        simSlot: 2,
        isOutgoing: false,
        isRead: true,
      ),
      (
        smsId: -700006,
        address: '09129876543',
        body: 'آره دیدم، ممنونم بابت پیگیری.',
        date: anchor.subtract(const Duration(days: 1, hours: 4, minutes: 40)),
        simSlot: 2,
        isOutgoing: true,
        isRead: true,
      ),
      (
        smsId: -700007,
        address: '09129876543',
        body: 'فقط فاکتور نهایی رو هم لطفاً تا شب بفرست.',
        date: anchor.subtract(const Duration(hours: 3)),
        simSlot: 1,
        isOutgoing: false,
        isRead: false,
      ),

      // ── مهدی کریمی ──
      (
        smsId: -700008,
        address: '09351112233',
        body: 'سلام مهدی، شماره‌کارت جدیدت رو می‌فرستی؟',
        date: anchor.subtract(const Duration(days: 4, hours: 2)),
        simSlot: 1,
        isOutgoing: true,
        isRead: true,
      ),
      (
        smsId: -700009,
        address: '09351112233',
        body: 'بفرما: 6037-9971-0000-1234 به نام مهدی کریمی',
        date: anchor.subtract(const Duration(days: 4, hours: 1, minutes: 50)),
        simSlot: 1,
        isOutgoing: false,
        isRead: true,
      ),
      (
        smsId: -700010,
        address: '09351112233',
        body: 'ممنون واریز شد برات.',
        date: anchor.subtract(const Duration(days: 4, hours: 1, minutes: 35)),
        simSlot: 1,
        isOutgoing: true,
        isRead: true,
      ),

      // ── مینا احمدی ──
      (
        smsId: -700011,
        address: '09194445566',
        body: 'سلام، کتابی که گفته بودی رو امروز پیدا کردم برات گرفتم.',
        date: anchor.subtract(const Duration(days: 6, hours: 6)),
        simSlot: 2,
        isOutgoing: false,
        isRead: true,
      ),
      (
        smsId: -700012,
        address: '09194445566',
        body: 'خیلی لطف کردی، آخر هفته می‌گیرم ازت.',
        date: anchor.subtract(const Duration(days: 6, hours: 5)),
        simSlot: 2,
        isOutgoing: true,
        isRead: true,
      ),
    ];

    final entities = samples
        .map(
          (s) => MessageEntity(
            smsId: s.smsId,
            address: s.address,
            normalizedAddress: normalizePhone(s.address),
            body: s.body,
            date: s.date,
            isRead: s.isRead,
            simSlot: s.simSlot,
            isOutgoing: s.isOutgoing,
            senderType: SenderType.contact,
            primaryCategory: 'contacts',
          ),
        )
        .toList();

    await repository.upsertMessages(entities);
    return entities.length;
  }

  /// Removes only synthetic contact chat records created by this seeder.
  Future<int> clearDemoData() {
    return repository.deleteBySmsIdRange(minDemoSmsId, maxDemoSmsId);
  }
}
