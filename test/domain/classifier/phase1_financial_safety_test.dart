import 'package:flutter_test/flutter_test.dart';
import 'package:sms_manager/domain/classifier/message_classifier.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/usecases/compute_bank_balances.dart';

void main() {
  const classifier = MessageClassifier();
  const balanceCalc = ComputeBankBalances();

  group('Phase 1 bank parser safety', () {
    test('does not classify long balance labels as debit transactions', () {
      const samples = [
        'بانک ملی\nمانده قابل برداشت: 50,000,000 ریال',
        'بانک ملت\nموجودی حساب فعلی: 12,000,000 ریال',
        'BankMelli\nBalance available: 5,000,000 Rial',
      ];

      for (final body in samples) {
        final result = classifier.classify(
          body: body,
          senderAddress: 'BankMelli',
          isContact: false,
        );
        expect(result.categoryId, 'bank', reason: body);
        expect(result.amountRial, isNull, reason: body);
        expect(result.txType, isNull, reason: body);
        expect(result.balanceRial, isNotNull, reason: body);
      }
    });

    test('excludes failed, cancelled, and reminder notices from cashflow tx', () {
      final failed = classifier.classify(
        body: 'بانک ملت\nبرداشت ناموفق از کارت *4532\nمانده: 50,000,000 ریال',
        senderAddress: 'BankMellat',
        isContact: false,
      );
      expect(failed.categoryId, 'bank');
      expect(failed.amountRial, isNull);
      expect(failed.txType, isNull);
      expect(failed.balanceRial, 50000000);

      final cancelled = classifier.classify(
        body: 'بانک سامان\nخرید 500,000 ریال لغو شده',
        senderAddress: 'BankSaman',
        isContact: false,
      );
      expect(cancelled.categoryId, 'bank');
      expect(cancelled.amountRial, isNull);
      expect(cancelled.txType, isNull);

      final reminder = classifier.classify(
        body: 'بانک ملی\nیادآوری سررسید قسط 2,000,000 ریال',
        senderAddress: 'BankMelli',
        isContact: false,
      );
      expect(reminder.categoryId, 'bank');
      expect(reminder.amountRial, isNull);
      expect(reminder.txType, isNull);
    });

    test('extracts real tx cleanly when preceded or followed by balance clause', () {
      final afterTx = classifier.classify(
        body: 'بانک ملت\nبرداشت 200,000 ریال از کارت *4532\nمانده قابل برداشت: 50,000,000 ریال',
        senderAddress: 'BankMellat',
        isContact: false,
      );
      expect(afterTx.categoryId, 'bank');
      expect(afterTx.amountRial, 200000);
      expect(afterTx.txType, TransactionType.debit);
      expect(afterTx.balanceRial, 50000000);
      expect(afterTx.cardTail, '4532');

      final beforeTx = classifier.classify(
        body: 'بانک ملت\nمانده قبلی: 1,000,000 ریال\nواریز 200,000 ریال',
        senderAddress: 'BankMellat',
        isContact: false,
      );
      expect(beforeTx.categoryId, 'bank');
      expect(beforeTx.amountRial, 200000);
      expect(beforeTx.txType, TransactionType.credit);
    });

    test('keeps bank festival/lottery prize promos out of bank without card/balance', () {
      final promo = classifier.classify(
        body: 'بانک ملی\nجشنواره بهاری! جایزه 100,000,000 ریال برای مشتریان',
        senderAddress: 'BankMelli',
        isContact: false,
      );
      expect(promo.categoryId, isNot('bank'));
    });
  });

  group('Phase 1 ComputeBankBalances deduplication', () {
    test('folds _default account SMS with single card tail instead of double-counting', () {
      final summary = balanceCalc.compute([
        MessageEntity(
          smsId: 1,
          address: 'BankMellat',
          normalizedAddress: 'BankMellat',
          body: 'برداشت از *4532 مانده 10,000,000 ریال',
          date: DateTime(2026, 12, 1, 10),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          cardTail: '4532',
          balanceRial: 10000000,
        ),
        MessageEntity(
          smsId: 2,
          address: 'BankMellat',
          normalizedAddress: 'BankMellat',
          body: 'واریز پایا مانده 10,500,000 ریال',
          date: DateTime(2026, 12, 2, 10),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          cardTail: null,
          balanceRial: 10500000,
        ),
      ]);

      expect(summary.totalBalanceRial, 10500000);
      expect(summary.banks.single.cards.length, 1);
      expect(summary.banks.single.cards.single.cardTail, '4532');
      expect(summary.banks.single.cards.single.balanceRial, 10500000);
    });

    test('continues summing two distinct card tails for the same bank', () {
      final summary = balanceCalc.compute([
        MessageEntity(
          smsId: 1,
          address: 'BankMellat',
          normalizedAddress: 'BankMellat',
          body: 'کارت *4532 مانده 10,000,000 ریال',
          date: DateTime(2026, 12, 1),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          cardTail: '4532',
          balanceRial: 10000000,
        ),
        MessageEntity(
          smsId: 2,
          address: 'BankMellat',
          normalizedAddress: 'BankMellat',
          body: 'کارت *9911 مانده 5,000,000 ریال',
          date: DateTime(2026, 12, 2),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          cardTail: '9911',
          balanceRial: 5000000,
        ),
      ]);

      expect(summary.totalBalanceRial, 15000000);
      expect(summary.banks.single.cards.length, 2);
    });
  });
}
