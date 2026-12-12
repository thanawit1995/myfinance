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
    'BackupRestoreScreen renders Auto Cloud Sync + Time Machine cleanly on mobile (390x844, Lumi Dark) logged out without overflow',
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
      expect(find.text('Time Machine (ย้อนเวลาข้อมูลฉุกเฉิน)'), findsOneWidget);
      expect(find.text('เข้าสู่ระบบด้วย Google เพื่อเริ่มซิงค์'), findsOneWidget);

      // Removed legacy clutter & manual checkpoint button must NOT exist
      expect(find.text('บันทึกจุดย้อนเวลาตอนนี้'), findsNothing);
      expect(find.text('ส่งออกไฟล์สำรอง (.db)'), findsNothing);
      expect(find.text('เครื่องมือขั้นสูงและฉุกเฉิน'), findsNothing);

      // Unmount ProviderScope & drain Drift stream cleanup timer before test exit
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'BackupRestoreScreen renders logged-in Cloud Sync & Time Machine on desktop (1280x900, Vault Light)',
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
      expect(find.text('ออกจากระบบคลาวด์'), findsOneWidget);
      expect(find.text('Time Machine (ย้อนเวลาข้อมูลฉุกเฉิน)'), findsOneWidget);
      expect(find.text('บันทึกจุดย้อนเวลาตอนนี้'), findsNothing);

      // Unmount ProviderScope & drain Drift stream cleanup timer before test exit
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
