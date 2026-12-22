import 'package:flutter_test/flutter_test.dart';
import 'package:sms_manager/core/utils/jalali_date.dart';
import 'package:sms_manager/core/utils/phone_normalizer.dart';

void main() {
  test('Core utilities smoke test', () {
    expect(normalizePhone('+989123456789'), '09123456789');
    expect(JalaliDate.fromDateTime(const JalaliDate(1405, 10, 1).toDateTime()),
        const JalaliDate(1405, 10, 1));
  });
}
