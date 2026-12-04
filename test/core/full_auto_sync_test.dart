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

    test('forcePushResetTables wipes transactions safely and does not pre-wipe recurring_rules before upsert', () {
      expect(SyncService.forcePushResetTables, contains('transactions'));
      expect(SyncService.forcePushResetTables, isNot(contains('recurring_rules')));
    });

    test('buildRecurringRuleUpsertCandidates & parseRecurringRuleFromCloud preserve schedule across both v2 and v1 Supabase schemas', () {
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
        destinationAccountId: 'acc-dest',
        categoryId: 'cat-2',
        amountSatang: 500000,
        currencyCode: 'USD',
        frequency: 'monthly',
        dayOfMonth: 10,
        nextRunDate: DateTime(2026, 12, 10, 9, 0),
        endDate: DateTime(2027, 12, 10),
        isActive: true,
        intervalUnits: 2,
        autoPost: false,
        lastPostedDate: DateTime(2026, 11, 10, 9, 0),
        note: '[work_period:prev_month]',
        createdAt: DateTime(2026, 10, 10),
        updatedAt: DateTime(2026, 11, 10, 9, 0),
        deletedAt: null,
      );

      final candidates = SyncService.buildRecurringRuleUpsertCandidates(
        [cowayRule, p4pRule],
        'user-1',
      );
      expect(candidates.length, 4);

      // Candidate 0 matches standard v2 supabase_schema.sql
      final standardV2 = candidates[0];
      expect(standardV2.first.containsKey('name'), isFalse);
      expect(standardV2.first.containsKey('account_id'), isFalse);
      expect(standardV2.first['title'], 'Coway - ตัดบัตรเครดิต');
      expect(standardV2.first['source_account_id'], 'acc-cc');
      expect(standardV2.first['day_of_month'], 5);

      // Candidate 1 matches original v1 live Supabase schema (name, account_id, next_due_date)
      final originalV1 = candidates[1];
      expect(originalV1.first.keys.toSet(), {
        'id',
        'user_id',
        'name',
        'account_id',
        'category_id',
        'transaction_type',
        'amount_satang',
        'frequency',
        'next_due_date',
        'note',
        'is_active',
        'sync_version',
        'created_at',
        'updated_at',
        'deleted_at',
      });
      expect(originalV1[0]['name'], 'Coway - ตัดบัตรเครดิต');
      expect(originalV1[0]['account_id'], 'acc-cc');
      expect(originalV1[0]['next_due_date'], '2026-12-05');
      expect(originalV1[1]['next_due_date'], '2026-12-10');

      // Round-trip v2 schema parse preserves exact nextRunDate & dayOfMonth
      final parsedV2Coway = SyncService.parseRecurringRuleFromCloud(
        standardV2[0],
        nowOverride: now,
      );
      expect(parsedV2Coway.nextRunDate.value.year, 2026);
      expect(parsedV2Coway.nextRunDate.value.month, 12);
      expect(parsedV2Coway.nextRunDate.value.day, 5);
      expect(parsedV2Coway.dayOfMonth.value, 5);
      expect(parsedV2Coway.lastPostedDate.value?.day, 5);
      expect(parsedV2Coway.autoPost.value, isTrue);

      // Round-trip v1 schema parse restores ALL fields losslessly & strips [sync_*] metadata from note
      final parsedV1Coway = SyncService.parseRecurringRuleFromCloud(
        originalV1[0],
        nowOverride: now,
      );
      expect(parsedV1Coway.title.value, 'Coway - ตัดบัตรเครดิต');
      expect(parsedV1Coway.sourceAccountId.value, 'acc-cc');
      expect(parsedV1Coway.nextRunDate.value.year, 2026);
      expect(parsedV1Coway.nextRunDate.value.month, 12);
      expect(parsedV1Coway.nextRunDate.value.day, 5);
      expect(parsedV1Coway.dayOfMonth.value, 5);
      expect(parsedV1Coway.autoPost.value, isTrue);
      expect(parsedV1Coway.lastPostedDate.value?.day, 5);
      expect(parsedV1Coway.note.value, 'Auto debit [dom:5]');
      expect(parsedV1Coway.note.value, isNot(contains('[sync_')));

      final parsedV1P4p = SyncService.parseRecurringRuleFromCloud(
        originalV1[1],
        nowOverride: now,
      );
      expect(parsedV1P4p.title.value, 'เงินส่งเสริมพิเศษ');
      expect(parsedV1P4p.sourceAccountId.value, 'acc-ktb');
      expect(parsedV1P4p.destinationAccountId.value, 'acc-dest');
      expect(parsedV1P4p.currencyCode.value, 'USD');
      expect(parsedV1P4p.intervalUnits.value, 2);
      expect(parsedV1P4p.autoPost.value, isFalse);
      expect(parsedV1P4p.endDate.value?.year, 2027);
      expect(parsedV1P4p.nextRunDate.value.year, 2026);
      expect(parsedV1P4p.nextRunDate.value.month, 12);
      expect(parsedV1P4p.nextRunDate.value.day, 10);
      expect(parsedV1P4p.dayOfMonth.value, 10);
      expect(parsedV1P4p.note.value, '[work_period:prev_month] [dom:10]');
      expect(parsedV1P4p.note.value, isNot(contains('[sync_')));
    });
  });
}
