import 'package:flutter_test/flutter_test.dart';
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
  });
}
