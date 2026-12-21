import 'package:flutter_test/flutter_test.dart';
import 'package:sms_manager/core/utils/jalali_date.dart';

void main() {
  group('JalaliDate.isLeapYear', () {
    test('matches Gregorian/Jalali round-trip across 130 years (1349..1479)', () {
      for (var jy = 1349; jy <= 1479; jy++) {
        final esfand30 = JalaliDate(jy, 12, 30).toDateTime();
        final roundTrip = JalaliDate.fromDateTime(esfand30);
        final actuallyLeap =
            roundTrip.year == jy && roundTrip.month == 12 && roundTrip.day == 30;
        expect(
          JalaliDate.isLeapYear(jy),
          actuallyLeap,
          reason: 'Mismatch for Jalali year $jy (roundTrip=$roundTrip)',
        );
      }
    });

    test('handles 1403 (leap) and 1405 (non-leap) accurately', () {
      expect(JalaliDate.isLeapYear(1403), isTrue);
      expect(JalaliDate.daysInMonth(1403, 12), 30);
      expect(JalaliDate(1403, 12, 30).toDateTime(), DateTime(2025, 3, 20));

      expect(JalaliDate.isLeapYear(1404), isFalse);
      expect(JalaliDate.daysInMonth(1404, 12), 29);

      expect(JalaliDate.isLeapYear(1405), isFalse);
      expect(JalaliDate.daysInMonth(1405, 12), 29);
      expect(JalaliDate(1405, 12, 29).toDateTime(), DateTime(2027, 3, 20));
      expect(JalaliDate(1406, 1, 1).toDateTime(), DateTime(2027, 3, 21));
    });
  });
}
