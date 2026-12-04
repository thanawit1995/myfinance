import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/sync/auth_service.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/backup/presentation/backup_restore_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late AppDatabase db;
  late SupabaseClient fakeSupabase;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(inMemoryConnection());
    fakeSupabase = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });

  tearDown(() async {
    await db.close();
  });

  User buildFakeUser() => User(
        id: 'user-test-1',
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: DateTime(2026, 12, 1).toIso8601String(),
        email: 'tester@example.com',
      );

  testWidgets(
    'BackupRestoreScreen renders 3 clean sections on mobile (390x844, Lumi Dark) logged out without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            supabaseClientProvider.overrideWithValue(fakeSupabase),
            currentUserProvider.overrideWithValue(null),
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
            home: const BackupRestoreScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('ซิงค์คลาวด์อัตโนมัติ'), findsOneWidget);
      expect(find.text('สำรองและกู้คืนไฟล์ออฟไลน์'), findsOneWidget);
      expect(find.text('ส่งออกไฟล์สำรอง (.db)'), findsOneWidget);
      expect(find.text('นำเข้าไฟล์สำรอง'), findsOneWidget);
      expect(find.text('เข้าสู่ระบบด้วย Google เพื่อเริ่มซิงค์'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('เครื่องมือขั้นสูงและฉุกเฉิน'), 200);
      await tester.pumpAndSettle();
      expect(find.text('เครื่องมือขั้นสูงและฉุกเฉิน'), findsOneWidget);

      // Advanced tools collapsed by default
      expect(find.text('ส่งเครื่องนี้ไปทับคลาวด์ (Force Push)'), findsNothing);

      // Unmount ProviderScope & drain Drift stream cleanup timer before test exit
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'BackupRestoreScreen renders logged-in tools on desktop (1280x900, Vault Light) and expands Advanced section cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            supabaseClientProvider.overrideWithValue(fakeSupabase),
            currentUserProvider.overrideWithValue(buildFakeUser()),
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
            home: const BackupRestoreScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('ซิงค์คลาวด์อัตโนมัติ'), findsOneWidget);
      expect(find.text('tester@example.com'), findsOneWidget);
      expect(find.text('ซิงค์ตอนนี้'), findsOneWidget);
      expect(find.text('ซิงค์อัตโนมัติเมื่อเปิดแอป'), findsOneWidget);

      // Collapsed initially
      expect(find.text('ส่งเครื่องนี้ไปทับคลาวด์ (Force Push)'), findsNothing);
      expect(find.text('ดึงจากคลาวด์มาทับเครื่องนี้ (Force Pull)'), findsNothing);

      // Expand Advanced & Emergency Tools
      await tester.ensureVisible(find.text('เครื่องมือขั้นสูงและฉุกเฉิน'));
      await tester.tap(find.text('เครื่องมือขั้นสูงและฉุกเฉิน'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('ซิงค์ใหม่ทั้งหมดสองทาง (Full Re-sync)'), findsOneWidget);
      expect(find.text('ล้างรายการประจำซ้ำซ้อน (Clean Duplicates)'), findsOneWidget);
      expect(find.text('ส่งเครื่องนี้ไปทับคลาวด์ (Force Push)'), findsOneWidget);
      expect(find.text('ดึงจากคลาวด์มาทับเครื่องนี้ (Force Pull)'), findsOneWidget);
      expect(find.text('ออกจากระบบคลาวด์'), findsOneWidget);

      // Unmount ProviderScope & drain Drift stream cleanup timer before test exit
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
