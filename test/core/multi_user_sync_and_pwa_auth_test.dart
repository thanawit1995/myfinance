import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/sync/auth_service.dart';
import 'package:myfinance/core/sync/sync_service.dart';

void main() {
  group('PWA Google OAuth Redirect URL', () {
    test('preserves trailing slash and strips query/hash for GitHub Pages PWA', () {
      expect(
        AuthService.buildWebRedirectUrl(
          Uri.parse('https://example.github.io/myfinance/'),
        ),
        'https://example.github.io/myfinance/',
      );

      expect(
        AuthService.buildWebRedirectUrl(
          Uri.parse('https://example.github.io/myfinance?to=Pealpeal&preset=lumi_en'),
        ),
        'https://example.github.io/myfinance/',
      );
    });

    test('strips /index.html and OAuth callback parameters', () {
      expect(
        AuthService.buildWebRedirectUrl(
          Uri.parse('https://example.github.io/myfinance/index.html?code=abc#access_token=xyz'),
        ),
        'https://example.github.io/myfinance/',
      );

      expect(
        AuthService.buildWebRedirectUrl(
          Uri.parse('https://localhost:8080/index.html'),
        ),
        'https://localhost:8080/',
      );
    });

    test('handles root origin with empty path', () {
      expect(
        AuthService.buildWebRedirectUrl(
          Uri.parse('https://ours.example.com'),
        ),
        'https://ours.example.com/',
      );
    });
  });

  group('Multi-User Composite PK Sync Support', () {
    test('multiUserConflictColumns targets (user_id, id)', () {
      expect(SyncService.multiUserConflictColumns, 'user_id,id');
    });

    test('isLegacyConflictConstraintError matches only 42P10 / missing ON CONFLICT constraint', () {
      expect(
        SyncService.isLegacyConflictConstraintError(
          'PostgrestException(message: there is no unique or exclusion constraint matching the ON CONFLICT specification, code: 42P10)',
        ),
        isTrue,
      );
      expect(
        SyncService.isLegacyConflictConstraintError(
          'ERROR: 42p10: no unique or exclusion constraint matching the ON CONFLICT',
        ),
        isTrue,
      );

      // Should NOT treat schema column errors, RLS errors, or network errors as 42P10
      expect(
        SyncService.isLegacyConflictConstraintError(
          "PostgrestException(message: Could not find the 'icon' column of 'accounts', code: PGRST204)",
        ),
        isFalse,
      );
      expect(
        SyncService.isLegacyConflictConstraintError(
          'PostgrestException(message: new row violates row-level security policy, code: 42501)',
        ),
        isFalse,
      );
      expect(
        SyncService.isLegacyConflictConstraintError('SocketException: Failed host lookup'),
        isFalse,
      );
    });

    test('phase_5_multi_user_composite_pk.sql covers all 21 synced tables with PRIMARY KEY (user_id, id) and rollback', () {
      final sqlFile = File('supabase/migrations/phase_5_multi_user_composite_pk.sql');
      expect(sqlFile.existsSync(), isTrue);

      final sql = sqlFile.readAsStringSync();
      for (final tableName in SyncService.syncedTableNames) {
        expect(
          sql,
          contains("'$tableName'"),
          reason: 'Migration must include table $tableName',
        );
      }

      expect(sql, contains('PRIMARY KEY (user_id, id)'));
      expect(sql, contains('ROLLBACK'));
      expect(sql, contains("NOTIFY pgrst, 'reload schema'"));
    });
  });
}
