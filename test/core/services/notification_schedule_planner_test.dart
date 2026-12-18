import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/services/notification_config.dart';
import 'package:myfinance/core/services/notification_schedule_planner.dart';
import 'package:myfinance/core/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('NotificationConfig persistence', () {
    test('loads defaults and persists updated toggles and times', () async {
      SharedPreferences.setMockInitialValues({});
      final initial = await NotificationConfig.load();
      expect(initial.enabled, isTrue);
      expect(initial.creditCardDaysBefore, 3);
      expect(initial.recurringDaysBefore, 1);
      expect(initial.insuranceDaysBefore, 14);
      expect(initial.dailyReminderHour, 21);
      expect(initial.billReminderHour, 9);

      final updated = initial.copyWith(
        creditCardDaysBefore: 5,
        dailyReminderHour: 20,
        dailyReminderMinute: 30,
        insuranceEnabled: false,
      );
      await updated.save();

      final reloaded = await NotificationConfig.load();
      expect(reloaded.creditCardDaysBefore, 5);
      expect(reloaded.dailyReminderHour, 20);
      expect(reloaded.dailyReminderMinute, 30);
      expect(reloaded.insuranceEnabled, isFalse);
    });
  });

  group('NotificationSchedulePlanner unit tests', () {
    test('clamps dueDay 31 safely on short months and leap Feb', () {
      // April has 30 days
      final apr = NotificationSchedulePlanner.nextDateForDayOfMonth(
        DateTime(2026, 4, 10, 8, 0),
        31,
        9,
        0,
      );
      expect(apr, DateTime(2026, 4, 30, 9, 0));

      // Feb 2026 (non-leap) has 28 days
      final feb2026 = NotificationSchedulePlanner.nextDateForDayOfMonth(
        DateTime(2026, 2, 10, 8, 0),
        31,
        9,
        0,
      );
      expect(feb2026, DateTime(2026, 2, 28, 9, 0));

      // Feb 2024 (leap) has 29 days
      final feb2024 = NotificationSchedulePlanner.nextDateForDayOfMonth(
        DateTime(2024, 2, 10, 8, 0),
        31,
        9,
        0,
      );
      expect(feb2024, DateTime(2024, 2, 29, 9, 0));
    });

    test('returns empty list when master switch is disabled', () {
      final items = NotificationSchedulePlanner.planNotifications(
        config: const NotificationConfig(enabled: false),
        creditCards: const [
          CreditCardDueInput(
            accountId: 'cc-1',
            accountName: 'KTC',
            dueDay: 15,
            outstandingDebtSatang: 500000,
          ),
        ],
        recurringRules: const [],
        insurancePolicies: const [],
        isThai: true,
        referenceNow: DateTime(2026, 12, 1, 8, 0),
      );
      expect(items, isEmpty);
    });

    test('plans credit card, recurring within 30d, insurance within 60d, and daily reminder', () {
      final now = DateTime(2026, 12, 1, 22, 0); // past 21:00 -> daily reminder moves to Dec 2

      final recurringDueIn10d = RecurringRule(
        id: 'rec-1',
        title: 'Condo Rent',
        transactionType: 'expense',
        sourceAccountId: 'acc-1',
        destinationAccountId: null,
        categoryId: null,
        amountSatang: 1200000,
        currencyCode: 'THB',
        frequency: 'monthly',
        dayOfMonth: 11,
        nextRunDate: DateTime(2026, 12, 11),
        endDate: null,
        isActive: true,
        intervalUnits: 1,
        autoPost: false,
        lastPostedDate: null,
        note: null,
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
      );

      final recurringTooFar = RecurringRule(
        id: 'rec-far',
        title: 'Next Year Annual Fee',
        transactionType: 'expense',
        sourceAccountId: 'acc-1',
        destinationAccountId: null,
        categoryId: null,
        amountSatang: 100000,
        currencyCode: 'THB',
        frequency: 'yearly',
        dayOfMonth: 25,
        nextRunDate: DateTime(2027, 2, 25),
        endDate: null,
        isActive: true,
        intervalUnits: 1,
        autoPost: false,
        lastPostedDate: null,
        note: null,
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
      );

      final policy = InsurancePolicy(
        id: 'pol-1',
        policyName: 'AIA Health',
        insuranceType: 'health',
        sumInsuredSatang: 100000000,
        medicalCoverageSatang: 50000000,
        annualPremiumSatang: 2500000,
        dueDate: null,
        totalPeriods: 10,
        paymentDueDay: 20,
        paymentDueMonth: 12,
        note: null,
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
        syncVersion: 1,
      );

      final items = NotificationSchedulePlanner.planNotifications(
        config: const NotificationConfig(
          enabled: true,
          creditCardEnabled: true,
          creditCardDaysBefore: 3,
          recurringEnabled: true,
          recurringDaysBefore: 1,
          insuranceEnabled: true,
          insuranceDaysBefore: 14,
          dailyReminderEnabled: true,
          dailyReminderHour: 21,
          dailyReminderMinute: 0,
          billReminderHour: 9,
          billReminderMinute: 0,
        ),
        creditCards: const [
          CreditCardDueInput(
            accountId: 'cc-ktc',
            accountName: 'KTC Platinum',
            dueDay: 10,
            outstandingDebtSatang: 450000,
          ),
        ],
        recurringRules: [recurringDueIn10d, recurringTooFar],
        insurancePolicies: [policy],
        isThai: true,
        referenceNow: now,
      );

      // Expected:
      // - Daily reminder: Dec 2 21:00 (1)
      // - Insurance: Dec 6 (14d before), Dec 17 (3d before), Dec 20 (due) (3)
      // - Credit card: Dec 7 (3d before), Dec 10 (due) (2)
      // - Recurring: Dec 10 (1d before), Dec 11 (due) (2)
      // Total = 8 items, sorted chronologically
      expect(items.length, 8);
      expect(items.first.category, ScheduledNotificationItem.categoryDaily);
      expect(items.first.scheduledAt, DateTime(2026, 12, 2, 21, 0));
      expect(items.first.repeatsDaily, isTrue);

      final ccAlerts = items
          .where((e) => e.category == ScheduledNotificationItem.categoryCreditCard)
          .toList();
      expect(ccAlerts.length, 2);
      expect(ccAlerts.first.body, contains('฿4,500.00'));

      final recAlerts = items
          .where((e) => e.category == ScheduledNotificationItem.categoryRecurring)
          .toList();
      expect(recAlerts.length, 2);
      expect(recAlerts.any((e) => e.title.contains('Condo Rent')), isTrue);
      expect(recAlerts.any((e) => e.title.contains('Annual Fee')), isFalse);

      final insAlerts = items
          .where((e) => e.category == ScheduledNotificationItem.categoryInsurance)
          .toList();
      expect(insAlerts.length, 3);
      expect(insAlerts.last.scheduledAt, DateTime(2026, 12, 20, 9, 0));
    });

    test('NotificationService.loadUpcomingPreview loads from in-memory AppDatabase', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(db.close);

      final now = DateTime(2026, 12, 1, 8, 0);
      await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              id: 'cc-1',
              name: 'SCB CardX',
              accountType: 'credit_card',
              currencyCode: 'THB',
              isDomestic: true,
              dueDay: const Value(15),
              closingDay: const Value(25),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final items = await NotificationService.loadUpcomingPreview(
        db,
        isThai: false,
        referenceNow: now,
      );

      expect(
        items.any((e) =>
            e.category == ScheduledNotificationItem.categoryCreditCard &&
            e.title.contains('SCB CardX')),
        isTrue,
      );
      expect(
        items.any((e) => e.category == ScheduledNotificationItem.categoryDaily),
        isTrue,
      );
    });
  });
}
