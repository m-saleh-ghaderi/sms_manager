import '../../domain/repositories/message_repository.dart';
import 'debug_bank_sms_seeder.dart';
import 'debug_contacts_sms_seeder.dart';
import 'debug_discount_sms_seeder.dart';

/// Purges all synthetic demo SMS records (`smsId` in `-999999..-700001`)
/// inserted by debug seeders without touching any real device SMS (`smsId > 0`).
Future<int> purgeAllDemoSmsData(IMessageRepository repository) async {
  final clearTasks = <Future<int> Function()>[
    DebugBankSmsSeeder(repository: repository).clearDemoData,
    DebugDiscountSmsSeeder(repository: repository).clearDemoData,
    DebugContactsSmsSeeder(repository: repository).clearDemoData,
  ];
  var deleted = 0;
  for (final clear in clearTasks) {
    deleted += await clear();
  }
  return deleted;
}
