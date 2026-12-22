import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_manager/core/security/biometric_auth_service.dart';
import 'package:sms_manager/core/security/biometric_lock_controller.dart';
import 'package:sms_manager/core/security/pin_hasher.dart';
import 'package:sms_manager/core/utils/jalali_date.dart';
import 'package:sms_manager/domain/entities/category_info.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/usecases/compute_bank_balances.dart';
import 'package:sms_manager/features/home/presentation/widgets/category_grid.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';

class _StubBiometricAuth implements IBiometricAuthService {
  const _StubBiometricAuth();

  @override
  Future<BiometricAuthResult> authenticate({
    required String title,
    String subtitle = '',
    String description = '',
  }) async =>
      const BiometricAuthResult(outcome: BiometricAuthOutcome.cancelled);

  @override
  Future<BiometricCapability> getCapability() async => BiometricCapability.none;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 4 PinHasher v2 & backward compatibility', () {
    test('hashes with v2 prefix and verifies both v2 and legacy v1 digests', () {
      final salt = PinHasher.generateSalt();
      final v2Hash = PinHasher.hashPin('۱۲۳۴', salt);
      expect(v2Hash.startsWith('v2:'), isTrue);
      expect(PinHasher.verifyPin('1234', salt, v2Hash), isTrue);
      expect(PinHasher.verifyPin('9999', salt, v2Hash), isFalse);

      final v1Hash = PinHasher.hashPinLegacyV1('4321', salt);
      expect(v1Hash.startsWith('v2:'), isFalse);
      expect(PinHasher.verifyPin('۴۳۲۱', salt, v1Hash), isTrue);
      expect(PinHasher.verifyPin('1111', salt, v1Hash), isFalse);
    });
  });

  group('Phase 4 BiometricLockController PIN rate limit', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('locks out PIN verification after 5 consecutive failures and resets on success', () async {
      final controller = BiometricLockController(
        authService: const _StubBiometricAuth(),
        preferencesProvider: SharedPreferences.getInstance,
        initialEnabled: true,
      );
      await controller.load();
      await controller.setFallbackPin('1234');

      // 4 wrong attempts do not lock out yet; correct PIN resets counter.
      for (var i = 0; i < 4; i++) {
        expect(controller.verifyFallbackPin('0000'), isFalse);
        expect(controller.isPinLockedOut, isFalse);
      }
      expect(controller.verifyFallbackPin('1234'), isTrue);
      expect(controller.pinFailedAttempts, 0);

      // 5 wrong attempts trigger cooldown, blocking even the valid PIN temporarily.
      for (var i = 0; i < 5; i++) {
        expect(controller.verifyFallbackPin('0000'), isFalse);
      }
      expect(controller.isPinLockedOut, isTrue);
      expect(controller.pinLockoutRemaining, greaterThan(Duration.zero));
      expect(controller.verifyFallbackPin('1234'), isFalse);
    });
  });

  group('Phase 4 JalaliDate & ComputeBankBalances basics', () {
    test('handles leap year 1403 vs non-leap year 1405 and roundtrips dates', () {
      expect(JalaliDate.isLeapYear(1403), isTrue);
      expect(JalaliDate.daysInMonth(1403, 12), 30);
      expect(JalaliDate.isLeapYear(1405), isFalse);
      expect(JalaliDate.daysInMonth(1405, 12), 29);

      const sample = JalaliDate(1405, 10, 1);
      expect(JalaliDate.fromDateTime(sample.toDateTime()), sample);
    });

    test('computes latest balance per bank and avoids double-counting null cardTail', () {
      const calc = ComputeBankBalances();
      final result = calc.compute([
        MessageEntity(
          smsId: 1,
          address: 'BankMelli',
          normalizedAddress: 'bankmelli',
          body: 'مانده: 1000',
          date: DateTime(2026, 12, 20),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملی',
          balanceRial: 1000,
        ),
        MessageEntity(
          smsId: 2,
          address: 'BankMelli',
          normalizedAddress: 'bankmelli',
          body: 'مانده: 2500',
          date: DateTime(2026, 12, 21),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملی',
          cardTail: '1234',
          balanceRial: 2500,
        ),
      ]);
      expect(result.totalBalanceRial, 2500);
      expect(result.banks.single.cards.single.cardTail, '1234');
    });
  });

  group('Phase 4 CategoryGrid drag guard', () {
    testWidgets('enables drag only when isEditingOrder is true', (tester) async {
      const cats = [
        CategoryInfo(
          id: 'bank',
          name: 'بانکی',
          icon: Icons.account_balance,
          color: Colors.blue,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CategoryGrid(
              categories: cats,
              isEditingOrder: false,
              onReorder: (_, _) {},
            ),
          ),
        ),
      );
      final gridOff = tester.widget<ReorderableGridView>(
        find.byType(ReorderableGridView),
      );
      expect(gridOff.dragEnabled, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CategoryGrid(
              categories: cats,
              isEditingOrder: true,
              onReorder: (_, _) {},
            ),
          ),
        ),
      );
      final gridOn = tester.widget<ReorderableGridView>(
        find.byType(ReorderableGridView),
      );
      expect(gridOn.dragEnabled, isTrue);
    });
  });
}
