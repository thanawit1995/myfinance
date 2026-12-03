import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/insurance/presentation/insurance_policy_form_dialog.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(inMemoryConnection());
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets(
    'Edit InsurancePolicyFormDialog renders cleanly on narrow mobile (390x844, Lumi Dark), updates live reminder, and saves exact satang',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime(2026, 12, 3);
      const id = 'pol-mobile-1';
      await db.into(db.insurancePolicies).insert(
            InsurancePoliciesCompanion.insert(
              id: id,
              policyName: 'ประกันสุขภาพพลัส',
              insuranceType: 'endowment',
              sumInsuredSatang: 10000000,
              medicalCoverageSatang: 50000000,
              annualPremiumSatang: 4500000,
              createdAt: now,
              updatedAt: now,
            ),
          );
      final existing = (await db.insuranceDao.getPolicyById(id))!;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            theme: LumiTheme.darkTheme,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('th'), Locale('en')],
            locale: const Locale('th'),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => InsurancePolicyFormDialog.show(context, existingPolicy: existing),
                    child: const Text('Open Form'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Form'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('แก้ไขกรมธรรม์ประกันภัย'), findsOneWidget);
      expect(find.text('วงเงินค่ารักษาพยาบาล (บาท)'), findsOneWidget);
      expect(find.text('500000'), findsOneWidget);
      expect(find.text('ออมทรัพย์'), findsOneWidget);

      // Select Health chip
      await tester.tap(find.text('สุขภาพ'));
      await tester.pumpAndSettle();

      // Update annual premium to 48000.50 and due day to 12
      final fields = find.byType(TextFormField);
      // Order: [0] name, [1] premium, [2] sumInsured, [3] medicalCoverage, [4] totalPeriods, [5] dueDay, [6] note
      await tester.enterText(fields.at(1), '48000.50');
      await tester.enterText(fields.at(5), '12');
      await tester.pumpAndSettle();

      expect(find.textContaining('12 ตุลาคม'), findsOneWidget);

      await tester.ensureVisible(find.text('บันทึกการแก้ไข'));
      await tester.tap(find.text('บันทึกการแก้ไข'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final updated = (await db.insuranceDao.getPolicyById(id))!;
      expect(updated.insuranceType, 'health');
      expect(updated.annualPremiumSatang, 4800050);
      expect(updated.medicalCoverageSatang, 50000000);
      expect(updated.paymentDueDay, 12);
    },
  );

  testWidgets(
    'Edit InsurancePolicyFormDialog renders cleanly on desktop (1280x900, Vault Light) as 2-column Dialog without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime(2026, 12, 3);
      const id = 'pol-desktop-1';
      await db.into(db.insurancePolicies).insert(
            InsurancePoliciesCompanion.insert(
              id: id,
              policyName: 'AIA Life Care',
              insuranceType: 'life',
              sumInsuredSatang: 200000000,
              medicalCoverageSatang: 15000000,
              annualPremiumSatang: 3250000,
              createdAt: now,
              updatedAt: now,
            ),
          );
      final existing = (await db.insuranceDao.getPolicyById(id))!;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            theme: VaultTheme.lightTheme,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('th'), Locale('en')],
            locale: const Locale('th'),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => InsurancePolicyFormDialog.show(context, existingPolicy: existing),
                    child: const Text('Open Form'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Form'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('แก้ไขกรมธรรม์ประกันภัย'), findsOneWidget);
      expect(find.text('32500'), findsOneWidget);
      expect(find.text('2000000'), findsOneWidget);
      expect(find.text('150000'), findsOneWidget);
    },
  );
}
