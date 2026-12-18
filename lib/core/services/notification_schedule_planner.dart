import 'dart:math' as math;
import '../database/app_database.dart';
import '../money/money.dart';
import 'notification_config.dart';

/// Input summary for a credit card's upcoming due date notification.
class CreditCardDueInput {
  final String accountId;
  final String accountName;
  final int? dueDay;
  final int outstandingDebtSatang;

  const CreditCardDueInput({
    required this.accountId,
    required this.accountName,
    required this.dueDay,
    required this.outstandingDebtSatang,
  });
}

/// Deterministic notification item planned by [NotificationSchedulePlanner].
class ScheduledNotificationItem {
  static const String categoryCreditCard = 'credit_card';
  static const String categoryRecurring = 'recurring';
  static const String categoryInsurance = 'insurance';
  static const String categoryDaily = 'daily';

  static const String payloadQuickAdd = 'ours://notify/quick-add';
  static const String payloadCreditCards = 'ours://notify/credit-cards';
  static const String payloadRecurring = 'ours://notify/recurring';
  static const String payloadInsurance = 'ours://notify/insurance';

  final int id;
  final String category;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String payload;
  final bool repeatsDaily;

  const ScheduledNotificationItem({
    required this.id,
    required this.category,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.payload,
    this.repeatsDaily = false,
  });
}

/// Pure Dart schedule planner for credit card due dates, recurring bills,
/// insurance premiums, and daily expense logging reminders.
class NotificationSchedulePlanner {
  NotificationSchedulePlanner._();

  static const int dailyReminderId = 9001;
  static const int testNotificationId = 9999;
  static const int _maxOneShotAlerts = 40;

  /// Computes the next upcoming date for a monthly [dueDay] (1..31), clamping
  /// safely to the last day of short months (e.g. Feb 28/29, Apr 30).
  static DateTime nextDateForDayOfMonth(
    DateTime now,
    int dueDay,
    int hour,
    int minute,
  ) {
    final safeDay = dueDay.clamp(1, 31);
    final daysThisMonth = DateTime(now.year, now.month + 1, 0).day;
    final candidateThisMonth = DateTime(
      now.year,
      now.month,
      math.min(safeDay, daysThisMonth),
      hour,
      minute,
    );
    if (candidateThisMonth.isAfter(now)) {
      return candidateThisMonth;
    }

    final nextMonthAnchor = DateTime(now.year, now.month + 1, 1);
    final daysNextMonth =
        DateTime(nextMonthAnchor.year, nextMonthAnchor.month + 1, 0).day;
    return DateTime(
      nextMonthAnchor.year,
      nextMonthAnchor.month,
      math.min(safeDay, daysNextMonth),
      hour,
      minute,
    );
  }

  /// Plans all upcoming notifications chronologically from current DB inputs.
  static List<ScheduledNotificationItem> planNotifications({
    required NotificationConfig config,
    required List<CreditCardDueInput> creditCards,
    required List<RecurringRule> recurringRules,
    required List<InsurancePolicy> insurancePolicies,
    required bool isThai,
    DateTime? referenceNow,
  }) {
    if (!config.enabled) return const [];

    final now = referenceNow ?? DateTime.now();
    final oneShotItems = <ScheduledNotificationItem>[];

    // 1. Credit Cards
    if (config.creditCardEnabled) {
      for (final card in creditCards) {
        if (card.dueDay == null) continue;
        final dueAt = nextDateForDayOfMonth(
          now,
          card.dueDay!,
          config.billReminderHour,
          config.billReminderMinute,
        );
        final debtSuffix = card.outstandingDebtSatang > 0
            ? (isThai
                ? ' ยอดค้างชำระ ${Money(card.outstandingDebtSatang).format(symbol: '฿')}'
                : ' Balance ${Money(card.outstandingDebtSatang).format(symbol: '฿')}')
            : '';

        if (config.creditCardDaysBefore > 0) {
          final advanceAt =
              dueAt.subtract(Duration(days: config.creditCardDaysBefore));
          if (advanceAt.isAfter(now)) {
            oneShotItems.add(
              ScheduledNotificationItem(
                id: _stableId('cc_pre_${card.accountId}_${dueAt.month}_${dueAt.day}'),
                category: ScheduledNotificationItem.categoryCreditCard,
                scheduledAt: advanceAt,
                title: isThai
                    ? 'อีก ${config.creditCardDaysBefore} วัน ครบกำหนดจ่าย ${card.accountName}'
                    : '${card.accountName} due in ${config.creditCardDaysBefore} days',
                body: isThai
                    ? 'เตรียมชำระบัตรเครดิตวันที่ ${dueAt.day}/${dueAt.month}/${dueAt.year}$debtSuffix'
                    : 'Payment due on ${dueAt.day}/${dueAt.month}/${dueAt.year}$debtSuffix',
                payload: ScheduledNotificationItem.payloadCreditCards,
              ),
            );
          }
        }

        if (dueAt.isAfter(now)) {
          oneShotItems.add(
            ScheduledNotificationItem(
              id: _stableId('cc_due_${card.accountId}_${dueAt.month}_${dueAt.day}'),
              category: ScheduledNotificationItem.categoryCreditCard,
              scheduledAt: dueAt,
              title: isThai
                  ? 'วันนี้ครบกำหนดชำระ ${card.accountName}'
                  : '${card.accountName} payment due today',
              body: isThai
                  ? 'อย่าลืมชำระบัตรเครดิตและบันทึกใน OURS$debtSuffix'
                  : 'Remember to pay your card and log it in OURS$debtSuffix',
              payload: ScheduledNotificationItem.payloadCreditCards,
            ),
          );
        }
      }
    }

    // 2. Recurring Rules & Bills (within next 30 days)
    if (config.recurringEnabled) {
      final horizon = now.add(const Duration(days: 30));
      for (final rule in recurringRules) {
        if (!rule.isActive || rule.deletedAt != null) continue;
        final nextLocal = rule.nextRunDate.toLocal();
        final dueAt = DateTime(
          nextLocal.year,
          nextLocal.month,
          nextLocal.day,
          config.billReminderHour,
          config.billReminderMinute,
        );
        if (dueAt.isAfter(horizon)) continue;

        final amountText = Money(rule.amountSatang).format(symbol: '฿');
        final isIncome = rule.transactionType == 'income';

        if (config.recurringDaysBefore > 0) {
          final advanceAt =
              dueAt.subtract(Duration(days: config.recurringDaysBefore));
          if (advanceAt.isAfter(now)) {
            oneShotItems.add(
              ScheduledNotificationItem(
                id: _stableId('rec_pre_${rule.id}_${dueAt.year}_${dueAt.month}_${dueAt.day}'),
                category: ScheduledNotificationItem.categoryRecurring,
                scheduledAt: advanceAt,
                title: isThai
                    ? 'อีก ${config.recurringDaysBefore} วัน: ${rule.title}'
                    : 'In ${config.recurringDaysBefore}d: ${rule.title}',
                body: isThai
                    ? '${isIncome ? "รายรับประจำ" : "บิลประจำ"} $amountText (${dueAt.day}/${dueAt.month}/${dueAt.year})'
                    : '${isIncome ? "Recurring income" : "Recurring bill"} $amountText on ${dueAt.day}/${dueAt.month}/${dueAt.year}',
                payload: ScheduledNotificationItem.payloadRecurring,
              ),
            );
          }
        }

        if (dueAt.isAfter(now)) {
          oneShotItems.add(
            ScheduledNotificationItem(
              id: _stableId('rec_due_${rule.id}_${dueAt.year}_${dueAt.month}_${dueAt.day}'),
              category: ScheduledNotificationItem.categoryRecurring,
              scheduledAt: dueAt,
              title: isThai
                  ? 'วันนี้ครบกำหนด: ${rule.title}'
                  : 'Due today: ${rule.title}',
              body: isThai
                  ? 'ยอดรายการ $amountText — แตะเพื่อตรวจสอบหรือยืนยัน'
                  : 'Amount $amountText — tap to review or confirm',
              payload: ScheduledNotificationItem.payloadRecurring,
            ),
          );
        }
      }
    }

    // 3. Insurance Policies (within next 60 days)
    if (config.insuranceEnabled) {
      final horizon = now.add(const Duration(days: 60));
      for (final policy in insurancePolicies) {
        if (policy.deletedAt != null) continue;
        final dueDate = _resolveNextPolicyDueDate(policy, now, config);
        if (dueDate == null || dueDate.isAfter(horizon)) continue;

        final premiumText =
            Money(policy.annualPremiumSatang).format(symbol: '฿');

        if (config.insuranceDaysBefore > 0) {
          final advanceAt =
              dueDate.subtract(Duration(days: config.insuranceDaysBefore));
          if (advanceAt.isAfter(now)) {
            oneShotItems.add(
              ScheduledNotificationItem(
                id: _stableId('ins_pre_${policy.id}_${dueDate.year}_${dueDate.month}_${dueDate.day}'),
                category: ScheduledNotificationItem.categoryInsurance,
                scheduledAt: advanceAt,
                title: isThai
                    ? 'อีก ${config.insuranceDaysBefore} วัน ชำระเบี้ย ${policy.policyName}'
                    : '${policy.policyName} premium due in ${config.insuranceDaysBefore}d',
                body: isThai
                    ? 'เบี้ยประกัน $premiumText ครบกำหนด ${dueDate.day}/${dueDate.month}/${dueDate.year}'
                    : 'Premium $premiumText due on ${dueDate.day}/${dueDate.month}/${dueDate.year}',
                payload: ScheduledNotificationItem.payloadInsurance,
              ),
            );
          }
        }

        if (config.insuranceDaysBefore > 3) {
          final threeDaysAt = dueDate.subtract(const Duration(days: 3));
          if (threeDaysAt.isAfter(now)) {
            oneShotItems.add(
              ScheduledNotificationItem(
                id: _stableId('ins_3d_${policy.id}_${dueDate.year}_${dueDate.month}_${dueDate.day}'),
                category: ScheduledNotificationItem.categoryInsurance,
                scheduledAt: threeDaysAt,
                title: isThai
                    ? 'อีก 3 วัน ชำระเบี้ย ${policy.policyName}'
                    : '${policy.policyName} due in 3 days',
                body: isThai
                    ? 'เบี้ยประกัน $premiumText เตรียมพร้อมก่อนวันครบกำหนด'
                    : 'Premium $premiumText — prepare before due date',
                payload: ScheduledNotificationItem.payloadInsurance,
              ),
            );
          }
        }

        if (dueDate.isAfter(now)) {
          oneShotItems.add(
            ScheduledNotificationItem(
              id: _stableId('ins_due_${policy.id}_${dueDate.year}_${dueDate.month}_${dueDate.day}'),
              category: ScheduledNotificationItem.categoryInsurance,
              scheduledAt: dueDate,
              title: isThai
                  ? 'วันนี้ครบกำหนดชำระเบี้ย ${policy.policyName}'
                  : '${policy.policyName} premium due today',
              body: isThai
                  ? 'เบี้ยประกัน $premiumText — แตะเพื่อบันทึกการชำระ'
                  : 'Premium $premiumText — tap to record payment',
              payload: ScheduledNotificationItem.payloadInsurance,
            ),
          );
        }
      }
    }

    oneShotItems.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    final capped = oneShotItems.take(_maxOneShotAlerts).toList();

    // 4. Daily Expense Logging Reminder
    if (config.dailyReminderEnabled) {
      var nextDaily = DateTime(
        now.year,
        now.month,
        now.day,
        config.dailyReminderHour,
        config.dailyReminderMinute,
      );
      if (!nextDaily.isAfter(now)) {
        nextDaily = nextDaily.add(const Duration(days: 1));
      }
      capped.add(
        ScheduledNotificationItem(
          id: dailyReminderId,
          category: ScheduledNotificationItem.categoryDaily,
          scheduledAt: nextDaily,
          title: isThai
              ? 'สรุปจดรายจ่ายวันนี้แล้วหรือยัง?'
              : 'Logged today\'s expenses yet?',
          body: isThai
              ? 'แตะเพื่อเปิดหน้าบันทึกด่วนใน 5 วินาที'
              : 'Tap to open Quick Add and stay on track',
          payload: ScheduledNotificationItem.payloadQuickAdd,
          repeatsDaily: true,
        ),
      );
    }

    capped.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return capped;
  }

  static DateTime? _resolveNextPolicyDueDate(
    InsurancePolicy policy,
    DateTime now,
    NotificationConfig config,
  ) {
    if (policy.paymentDueMonth != null && policy.paymentDueDay != null) {
      final m = policy.paymentDueMonth!.clamp(1, 12);
      final rawDay = policy.paymentDueDay!.clamp(1, 31);
      final maxDaysThisYear = DateTime(now.year, m + 1, 0).day;
      var candidate = DateTime(
        now.year,
        m,
        math.min(rawDay, maxDaysThisYear),
        config.billReminderHour,
        config.billReminderMinute,
      );
      if (!candidate.isAfter(now)) {
        final maxDaysNextYear = DateTime(now.year + 1, m + 1, 0).day;
        candidate = DateTime(
          now.year + 1,
          m,
          math.min(rawDay, maxDaysNextYear),
          config.billReminderHour,
          config.billReminderMinute,
        );
      }
      return candidate;
    }

    if (policy.dueDate != null) {
      final local = policy.dueDate!.toLocal();
      final candidate = DateTime(
        local.year,
        local.month,
        local.day,
        config.billReminderHour,
        config.billReminderMinute,
      );
      return candidate.isAfter(now) ? candidate : null;
    }
    return null;
  }

  static int _stableId(String key) {
    // FNV-1a 32-bit hash mapped safely to 10,000 .. 999,999,999
    int hash = 0x811c9dc5;
    for (int i = 0; i < key.length; i++) {
      hash ^= key.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return 10000 + (hash % 999900000);
  }
}
