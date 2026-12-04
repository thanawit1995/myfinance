import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/sync/sync_service.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/lumi_mascot_avatar.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Phase 2 Full Auto-Sync rules', () {
    test('syncedTableNames covers all 21 SQLite user tables including new modules', () {
      const expectedTables = {
        'accounts',
        'categories',
        'investment_portfolios',
        'assets',
        'fx_rates',
        'asset_prices',
        'insurance_policies',
        'liabilities',
        'budgets',
        'recurring_rules',
        'projects',
        'credit_card_installments',
        'transactions',
        'investment_lots',
        'investment_sales',
        'investment_incomes',
        'tax_deductions',
        'foreign_remittances',
        'tax_residency_records',
        'financial_health_settings',
        'balance_snapshots',
      };

      expect(SyncService.syncedTableNames.length, 21);
      expect(SyncService.syncedTableNames, expectedTables);
    });

    test('shouldAutoForcePullOnCloudReset detects resets from another device only once', () {
      final t1 = DateTime.utc(2026, 12, 4, 8, 0, 0);
      final t2 = DateTime.utc(2026, 12, 4, 9, 0, 0);

      // No cloud force push -> false
      expect(
        SyncService.shouldAutoForcePullOnCloudReset(
          cloudForcePushAt: null,
          localAppliedForcePushAt: null,
          cloudDeviceId: 'dev-a',
          localDeviceId: 'dev-b',
        ),
        isFalse,
      );

      // Same device that triggered force push -> false
      expect(
        SyncService.shouldAutoForcePullOnCloudReset(
          cloudForcePushAt: t1,
          localAppliedForcePushAt: null,
          cloudDeviceId: 'dev-a',
          localDeviceId: 'dev-a',
        ),
        isFalse,
      );

      // Another device triggered force push and this device hasn't applied it yet -> true
      expect(
        SyncService.shouldAutoForcePullOnCloudReset(
          cloudForcePushAt: t1,
          localAppliedForcePushAt: null,
          cloudDeviceId: 'dev-a',
          localDeviceId: 'dev-b',
        ),
        isTrue,
      );

      // Already applied t1 -> false
      expect(
        SyncService.shouldAutoForcePullOnCloudReset(
          cloudForcePushAt: t1,
          localAppliedForcePushAt: t1,
          cloudDeviceId: 'dev-a',
          localDeviceId: 'dev-b',
        ),
        isFalse,
      );

      // Newer force push t2 after t1 -> true
      expect(
        SyncService.shouldAutoForcePullOnCloudReset(
          cloudForcePushAt: t2,
          localAppliedForcePushAt: t1,
          cloudDeviceId: 'dev-a',
          localDeviceId: 'dev-b',
        ),
        isTrue,
      );
    });

    test('CustomMascotNotifier & CustomCardBgNotifier resetToDefault stamp prefUserPrefsUpdatedAt', () async {
      SharedPreferences.setMockInitialValues({
        'custom_lumi_mascot_base64': 'abc',
        'custom_lumi_card_bg_base64': 'def',
      });

      final mascotNotifier = CustomMascotNotifier();
      await mascotNotifier.resetToDefault();
      var prefs = await SharedPreferences.getInstance();
      final firstStamp = prefs.getString(SyncService.prefUserPrefsUpdatedAt);
      expect(firstStamp, isNotNull);
      expect(DateTime.tryParse(firstStamp!), isNotNull);
      expect(prefs.getString('custom_lumi_mascot_base64'), isNull);

      await prefs.remove(SyncService.prefUserPrefsUpdatedAt);
      final bgNotifier = CustomCardBgNotifier();
      await bgNotifier.resetToDefault();
      prefs = await SharedPreferences.getInstance();
      final secondStamp = prefs.getString(SyncService.prefUserPrefsUpdatedAt);
      expect(secondStamp, isNotNull);
      expect(DateTime.tryParse(secondStamp!), isNotNull);
      expect(prefs.getString('custom_lumi_card_bg_base64'), isNull);
    });

    test('forcePushResetTables includes recurring_rules and transactions', () {
      expect(SyncService.forcePushResetTables, contains('recurring_rules'));
      expect(SyncService.forcePushResetTables, contains('transactions'));
    });

    test('buildRecurringRuleUpsertCandidates & parseRecurringRuleFromCloud preserve schedule across Force Push/Pull', () {
      final now = DateTime(2026, 12, 4, 18, 0);
      final cowayRule = RecurringRule(
        id: 'rule-coway',
        title: 'Coway - ตัดบัตรเครดิต',
        transactionType: 'expense',
        sourceAccountId: 'acc-cc',
        destinationAccountId: null,
        categoryId: 'cat-1',
        amountSatang: 49000,
        currencyCode: 'THB',
        frequency: 'monthly',
        dayOfMonth: 5,
        nextRunDate: DateTime(2026, 12, 5, 9, 0),
        endDate: null,
        isActive: true,
        intervalUnits: 1,
        autoPost: true,
        lastPostedDate: DateTime(2026, 11, 5, 9, 0),
        note: 'Auto debit',
        createdAt: DateTime(2026, 10, 5),
        updatedAt: DateTime(2026, 11, 5, 9, 0),
        deletedAt: null,
      );
      final p4pRule = RecurringRule(
        id: 'rule-p4p',
        title: 'เงินส่งเสริมพิเศษ',
        transactionType: 'income',
        sourceAccountId: 'acc-ktb',
        destinationAccountId: null,
        categoryId: 'cat-2',
        amountSatang: 500000,
        currencyCode: 'THB',
        frequency: 'monthly',
        dayOfMonth: 10,
        nextRunDate: DateTime(2026, 12, 10, 9, 0),
        endDate: null,
        isActive: true,
        intervalUnits: 1,
        autoPost: true,
        lastPostedDate: DateTime(2026, 11, 10, 9, 0),
        note: null,
        createdAt: DateTime(2026, 10, 10),
        updatedAt: DateTime(2026, 11, 10, 9, 0),
        deletedAt: null,
      );

      final candidates = SyncService.buildRecurringRuleUpsertCandidates(
        [cowayRule, p4pRule],
        'user-1',
      );
      expect(candidates.length, 4);

      // Candidate 0 matches standard supabase_schema.sql (no 'name' or 'account_id' columns)
      final standard = candidates[0];
      expect(standard.first.containsKey('name'), isFalse);
      expect(standard.first.containsKey('account_id'), isFalse);
      expect(standard.first['title'], 'Coway - ตัดบัตรเครดิต');
      expect(standard.first['source_account_id'], 'acc-cc');
      expect(standard.first['day_of_month'], 5);

      // Candidate 1 preserves legacy fallback keys
      expect(candidates[1].first['name'], 'Coway - ตัดบัตรเครดิต');
      expect(candidates[1].first['account_id'], 'acc-cc');

      // Round-trip parse back into Drift Companion preserves exact nextRunDate & dayOfMonth
      final parsedCoway = SyncService.parseRecurringRuleFromCloud(
        standard[0],
        nowOverride: now,
      );
      expect(parsedCoway.nextRunDate.value.year, 2026);
      expect(parsedCoway.nextRunDate.value.month, 12);
      expect(parsedCoway.nextRunDate.value.day, 5);
      expect(parsedCoway.dayOfMonth.value, 5);
      expect(parsedCoway.lastPostedDate.value?.day, 5);
      expect(parsedCoway.autoPost.value, isTrue);

      final parsedP4p = SyncService.parseRecurringRuleFromCloud(
        standard[1],
        nowOverride: now,
      );
      expect(parsedP4p.nextRunDate.value.year, 2026);
      expect(parsedP4p.nextRunDate.value.month, 12);
      expect(parsedP4p.nextRunDate.value.day, 10);
      expect(parsedP4p.dayOfMonth.value, 10);

      // Legacy minimal cloud payload (missing day_of_month column) recovers dom from [dom:X] in note
      final minimalRow = candidates[2][1];
      expect(minimalRow.containsKey('day_of_month'), isFalse);
      final parsedFromMinimal = SyncService.parseRecurringRuleFromCloud(
        minimalRow,
        nowOverride: now,
      );
      expect(parsedFromMinimal.dayOfMonth.value, 10);
      expect(parsedFromMinimal.nextRunDate.value.day, 10);
    });
  });
}
