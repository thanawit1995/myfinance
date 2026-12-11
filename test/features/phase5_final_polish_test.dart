import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/sync/auth_service.dart'
    show AuthService, authServiceProvider, currentUserProvider, supabaseClientProvider;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:myfinance/core/theme/app_theme_style.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/backup/presentation/backup_restore_screen.dart';
import 'package:myfinance/features/recurring/presentation/recurring_rule_dialog.dart';
import 'package:myfinance/features/transactions/presentation/quick_add_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService implements AuthService {
  @override
  bool get isLoggedIn => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<AppDatabase> createSeededPhase5Db() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime.now();
    final seedDate = DateTime(now.year, 6, 15, 10, 0);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-thb',
            name: 'SCB Saving',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            isDefault: const Value(true),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-usd',
            name: 'Charles Schwab',
            accountType: 'brokerage',
            currencyCode: 'USD',
            isDomestic: false,
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-food',
            nameTh: 'อาหารและเครื่องดื่ม',
            nameEn: 'Food & Drink',
            categoryType: 'expense',
            isSystem: const Value(true),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-salary',
            nameTh: 'เงินเดือน',
            nameEn: 'Salary',
            categoryType: 'income',
            isSystem: const Value(true),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.projects).insert(
          ProjectsCompanion.insert(
            id: 'proj-japan',
            name: 'Japan Trip',
            targetBudgetSatang: 5000000,
            startDate: seedDate,
            endDate: seedDate.add(const Duration(days: 7)),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    return db;
  }

  Widget buildTestApp({
    required AppDatabase db,
    required Widget child,
    required AppThemeStyle style,
    required Brightness brightness,
  }) {
    final themeData = style == AppThemeStyle.lumi
        ? (brightness == Brightness.dark
            ? LumiTheme.darkTheme
            : LumiTheme.lightTheme)
        : (brightness == Brightness.dark
            ? VaultTheme.darkTheme
            : VaultTheme.lightTheme);

    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        supabaseClientProvider.overrideWithValue(
          SupabaseClient(
            'https://example.supabase.co',
            'test-anon-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
          ),
        ),
        authServiceProvider.overrideWithValue(_FakeAuthService()),
        currentUserProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        locale: const Locale('th'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: themeData,
        home: child,
      ),
    );
  }

  final modes = <(String, AppThemeStyle, Brightness)>[
    ('VAULT Light', AppThemeStyle.vault, Brightness.light),
    ('VAULT Dark', AppThemeStyle.vault, Brightness.dark),
    ('Lumi Light', AppThemeStyle.lumi, Brightness.light),
    ('Lumi Dark', AppThemeStyle.lumi, Brightness.dark),
  ];

  final viewports = <(String, Size)>[
    ('Mobile 390x844', const Size(390, 844)),
    ('PC 1280x900', const Size(1280, 900)),
  ];

  group('Phase 5 Final Polish — 4 Themes x 2 Viewports', () {
    for (final (modeLabel, style, brightness) in modes) {
      for (final (sizeLabel, size) in viewports) {
        testWidgets('QuickAddScreen renders cleanly on $modeLabel ($sizeLabel)',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          FlutterSecureStorage.setMockInitialValues({});
          final db = await createSeededPhase5Db();
          addTearDown(() => db.close());

          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            buildTestApp(
              db: db,
              style: style,
              brightness: brightness,
              child: const QuickAddScreen(),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(QuickAddScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets(
            'BackupRestoreScreen renders cleanly on $modeLabel ($sizeLabel)',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          FlutterSecureStorage.setMockInitialValues({});
          final db = await createSeededPhase5Db();
          addTearDown(() => db.close());

          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            buildTestApp(
              db: db,
              style: style,
              brightness: brightness,
              child: const BackupRestoreScreen(),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(BackupRestoreScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(Duration.zero);
        });

        testWidgets(
            'RecurringRuleDialog renders cleanly on $modeLabel ($sizeLabel)',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          FlutterSecureStorage.setMockInitialValues({});
          final db = await createSeededPhase5Db();
          addTearDown(() => db.close());

          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            buildTestApp(
              db: db,
              style: style,
              brightness: brightness,
              child: const Scaffold(
                body: Center(
                  child: RecurringRuleDialog(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(RecurringRuleDialog), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
