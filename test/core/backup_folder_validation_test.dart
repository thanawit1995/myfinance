import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/services/backup_restore_service.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BackupRestoreService folder validation (Android Google Drive errno 30 fix)', () {
    late AppDatabase db;
    late BackupRestoreService service;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      db = AppDatabase.forTesting(inMemoryConnection());
      service = BackupRestoreService(
        db: db,
        secureStorage: const FlutterSecureStorage(),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('rejects root "/", virtual content://, and system paths with BackupFolderAccessException instead of errno 30', () async {
      for (final invalidPath in ['/', r'\', '', 'content://com.google.android.apps.docs/tree', '/MyFinance_Backup']) {
        await expectLater(
          () => service.setDesignatedBackupDirectory(invalidPath),
          throwsA(isA<BackupFolderAccessException>()),
        );
      }
      final stored = await service.getDesignatedBackupDirectory();
      expect(stored, isNull);
    });

    test('accepts a valid writable directory, creates MyFinance_Backup subfolder, and cleans probe file', () async {
      final tempRoot = await Directory.systemTemp.createTemp('ours_backup_test_');
      addTearDown(() async {
        if (await tempRoot.exists()) {
          await tempRoot.delete(recursive: true);
        }
      });

      final configured = await service.setDesignatedBackupDirectory(tempRoot.path);
      expect(configured, p.join(tempRoot.path, 'MyFinance_Backup'));
      expect(await Directory(configured).exists(), isTrue);
      expect(await File(p.join(configured, '.myfinance_write_test')).exists(), isFalse);
      expect(await service.getDesignatedBackupDirectory(), configured);
    });
  });
}
